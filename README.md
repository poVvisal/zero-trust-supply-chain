# Zero-Trust Software Supply Chain Gate

> **Kubernetes platform teams prevent 100% of unsigned, untrusted, or misconfigured deployments from reaching production by enforcing Checkov pre-merge IaC scanning, keyless GitHub OIDC Cosign digest signing with attached SPDX SBOMs, and Kyverno runtime admission verification—replacing mutable `:latest` image tags and manual security reviews.**

**0 Static Secrets** (no Cosign keys, no GHCR PATs, no AWS keys) · **3 Enforced Gates** (Checkov IaC, Trivy CVE, Kyverno Admission) · **100% `@sha256:...` Digest-Pinned**

---

## Architecture

```mermaid
flowchart LR
    DEV["Dev Push (main)"] --> CHK["Checkov IaC Gate"]
    CHK --> BLD["Build & Push GHCR (@sha256)"]
    BLD --> SBOM["Syft SPDX + Cosign Keyless"]
    SBOM --> TRV["Trivy CVE Gate (.trivyignore)"]
    SBOM --> REK["Sigstore Fulcio & Rekor"]
    TRV --> GHCR["GHCR Public Registry"]
    GHCR --> KYV["Kyverno Admission (K3s EC2)"]
    REK --> KYV
    KYV --> POD["Verified Non-Root Pod (:8080)"]
```

### Keyless OIDC Chain of Custody

```mermaid
sequenceDiagram
    participant GHA as GitHub Actions (main)
    participant SIG as Fulcio & Rekor
    participant REG as GHCR (@sha256)
    participant KYV as Kyverno (K3s default)

    GHA->>REG: Push distroless image & capture @sha256 digest
    GHA->>SIG: Present OIDC JWT (issuer + exact workflow subject)
    SIG-->>GHA: Issue short-lived cert & immutable Rekor log entry
    GHA->>REG: Attach Cosign signature + SPDX JSON SBOM attestation
    KYV->>REG: Fetch digest signature on Pod creation
    KYV->>SIG: Verify cert issuer, exact subject & Rekor log
    KYV-->>KYV: Admit signed pod / Deny unsigned rogue pod
```

---

## Non-Negotiable Security Guardrails

| Control | Implementation |
| :--- | :--- |
| **Immutable Digests Only** | CI captures `steps.build.outputs.digest` (`@sha256:...`) and passes that exact digest to Syft, Cosign, Trivy, and `k8s/deployment.yaml`—never `:latest`. |
| **Keyless OIDC Signing** | Uses GitHub Actions `id-token: write` with Sigstore Fulcio & Rekor. Zero private keys in GitHub Secrets. |
| **Shift-Left IaC Gate** | `checkov -d terraform/ --framework terraform --compact` halts CI before any container build if IaC has misconfigurations. |
| **Hardened Container & Pod** | Multi-stage Go (`golang:1.27-alpine` → `gcr.io/distroless/static-debian12:nonroot`), `USER 10001:10001`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`. |
| **Audited CVE Governance** | `aquasecurity/trivy-action@0.35.0` (`HIGH,CRITICAL`, `--exit-code 1`) paired with Git-reviewed `.trivyignore` requiring reason, owner, and expiration date per CVE. |
| **Runtime Admission Gate** | Kyverno v1.20 `ImageValidatingPolicy` (`policies.kyverno.io/v1`, `validationActions: [Deny]`, `namespaceSelector: default`) rejects any image lacking a valid Rekor-logged signature from `poVvisal/zero-trust-supply-chain/.github/workflows/supply-chain.yml@refs/heads/main`. |

---

## Proof of Enforcement (Break-It-On-Purpose Results)

### Test 1 — Shift-Left IaC Gate (Checkov)
Pushing `terraform/main.tf` with `acl = "public-read"` and no public-access block or versioning caused Checkov to fail CI (`Passed checks: 6, Failed checks: 8`, catching `CKV2_AWS_6`, `CKV_AWS_20`, `CKV_AWS_21`) before building any image. Hardening `terraform/main.tf` with `aws_s3_bucket_public_access_block`, `AES256` encryption, and versioning turned the gate green.

![Checkov IaC Failure](docs/screenshots/test1-checkov-fail.png)

### Bonus Gate Proof — Trivy CVE Blocking
Building initially with `golang:1.24-alpine` produced **0 OS CVEs** on `distroless/static-debian12` but triggered Trivy's `HIGH,CRITICAL` gate on **23 real Go 1.24 stdlib CVEs**. Upgrading the builder stage to `golang:1.27-alpine` eliminated all 23 CVEs and passed the gate cleanly.

### Test 2 — Runtime Unsigned Pod Rejection (Kyverno)
Running an unsigned image in namespace `default`:
```bash
kubectl run rogue --image=nginx:latest --namespace=default
```
Kyverno intercepts the admission request and denies Pod creation (`failed to verify image ... no matching signatures`).

<!-- Drop your screenshot at docs/screenshots/test2-kyverno-block.png -->
<!-- ![Kyverno Unsigned Pod Block](docs/screenshots/test2-kyverno-block.png) -->

### Test 3 — Verified Digest Deploy & SPDX SBOM Attestation
Applying `k8s/deployment.yaml` pinned to the signed digest (`ghcr.io/povvisal/zero-trust-supply-chain@sha256:6b0be7d80cdf31e89f9a40b1e43e603e4f9a5c8690f7d9aa26203dea6e0812c7`):
- Kyverno verifies the OIDC `issuer`, exact workflow `subject`, and Rekor transparency log entry, admitting the Pod.
- The non-root container starts and responds `200 OK` with `{"status":"ok","version":"1.0.0"}` on `GET /health`.
- `cosign verify-attestation --type spdxjson` cryptographically verifies the attached SPDX JSON SBOM.

<!-- Drop your screenshot at docs/screenshots/test3-verified-deploy.png -->
<!-- ![Verified Digest Deploy](docs/screenshots/test3-verified-deploy.png) -->

---

## Quick-Start Reproduction

### 1. Trigger CI Pipeline
Push to `main` (zero GitHub Secrets required—`GITHUB_TOKEN` and OIDC are automatic). After the first green push, set the `zero-trust-supply-chain` package visibility to **Public** in GitHub Packages.

### 2. Provision K3s + Single-Replica Kyverno on Ubuntu EC2 (`t3.medium`, 4GB RAM)
```bash
git clone https://github.com/poVvisal/zero-trust-supply-chain.git
cd zero-trust-supply-chain
chmod +x scripts/*.sh
./scripts/setup-ec2-k3s-kyverno.sh
```

![K3s and Single-Replica Kyverno Ready on EC2](docs/screenshots/k3s-kyverno-ready.png)

### 3. Run All Runtime Gates
```bash
export KUBECONFIG="$HOME/.kube/config"
./scripts/verify-gates.sh
```

---

## Repository Structure

```text
├── app/
│   ├── main.go                       # 39-line Go stdlib /health server (:8080)
│   ├── go.mod                        # Zero external dependencies
│   └── Dockerfile                    # Multi-stage distroless:nonroot (USER 10001:10001)
├── terraform/
│   └── main.tf                       # Hardened S3 bucket (zero static AWS credentials)
├── .github/workflows/
│   └── supply-chain.yml              # Checkov -> Build/Digest -> Syft -> Cosign -> Trivy
├── k8s/
│   ├── kyverno-policy.yaml           # ImageValidatingPolicy (policies.kyverno.io/v1, Keyless OIDC + Rekor)
│   └── deployment.yaml               # Hardened Deployment pinned to @sha256 digest
├── scripts/
│   ├── setup-ec2-k3s-kyverno.sh      # Single-node K3s + Helm + single-replica Kyverno
│   └── verify-gates.sh               # Automated Test 2, Test 3 & SBOM attestation proof
├── docs/plan/
│   ├── project-plan.md               # Scoping, Rabbit Holes, Lightweight RFC & log
│   └── pitch-blueprint.md            # 7-slide technical walkthrough blueprint
└── .trivyignore                      # Audited CVE risk-acceptance policy
```

---

## Honest Trade-Offs, Bottleneck & Day-2 Roadmap

- **Why K3s on `t3.medium` instead of EKS:** Avoids ~20-minute provisioning and ~\$72/month control-plane cost while exercising identical Kubernetes `ValidatingWebhookConfiguration` enforcement. Trade-off: single-node SPoF, zero HA.
- **Single Biggest System Bottleneck:** Synchronous external calls from Kyverno's admission webhook to `ghcr.io` and `rekor.sigstore.dev` (risk of hitting Kubernetes's webhook timeout under >20 pods/sec burst scheduling on 1 replica).
- **Day-2 Production Upgrades:**
  1. Scale Kyverno to `replicas >= 3` with signature caching and extend policy cluster-wide (excluding `kube-system` and `kyverno`).
  2. Deploy **Trivy Operator** in-cluster for continuous post-deploy CVE re-scanning against attached SPDX SBOMs.
  3. Enforce GitHub branch protection + required PR reviews on `main` and add Kyverno `attestations` checks for SPDX predicates.
