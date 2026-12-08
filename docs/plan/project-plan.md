# Project Plan: Zero-Trust Software Supply Chain Gate

> **Status:** `Complete`  
> **Last Updated:** `2026-12-08`  
> **Deadline:** `4 hours (solo build, single sitting — includes 45-min Demo Buffer)`  
> **Current Phase / Active Milestone:** `Complete — All 4 Phases Built & Documented`

---

## 1. Context & Constraints

| Dimension | Confirmed Value |
| :--- | :--- |
| **Project Goal** | Build an end-to-end Zero-Trust Software Supply Chain Gate (`poVvisal/zero-trust-supply-chain`) that blocks misconfigured IaC pre-merge, produces Cosign-signed immutable container digests with attested SPDX SBOMs and Trivy CVE gating in CI, and enforces cryptographic admission control in Kubernetes. |
| **Definition of Done (DoD)** | Three live, verifiable proof tests with captured outputs: (1) **IaC Gate** — Checkov fails CI on an unencrypted/public Terraform S3 bucket and passes after fix; (2) **Runtime Block** — Kyverno rejects `kubectl run rogue --image=nginx:latest` with a signature verification error; (3) **Verified Deploy** — `k8s/deployment.yaml` pinned to the Cosign-signed `ghcr.io/povvisal/zero-trust-supply-chain@sha256:...` digest starts cleanly and serves `GET /health` (`200 OK`). |
| **Exact Deadline & Team** | 4 hours total (solo build, single sitting), including a dedicated 45-minute Demo Buffer (18.75% of build window, zero new features). |
| **Target Audience** | DevSecOps / Cloud Security hiring managers & technical interviewers (portfolio repository + live walkthrough / pitch). |
| **Stack & Integration Constraints** | Immutable `@sha256:...` digests only; Keyless Sigstore Cosign via GitHub OIDC (`id-token: write`); Go stdlib `/health` API (`:8080`) on multi-stage `gcr.io/distroless/static-debian12:nonroot` (`USER 10001:10001`); hardened K8s `securityContext`; Public GitHub repo + public GHCR package; Terraform scoped to static S3 bucket for Checkov CI scan only; AWS EC2 `t3.medium` (4GB RAM, Ubuntu) running K3s + single-replica Kyverno (`namespaces: ["default"]`, signature verification in Kyverno + `cosign verify-attestation` CLI check for SPDX SBOM). |
| **Budget & Compliance Limits** | Zero static AWS credentials or Cosign private keys in repo/CI; GitHub Actions & GHCR at \$0 (public repo); AWS EC2 `t3.medium` at ~\$0.04/hr while running (terminate after demo). |

---

## 2. Phase A: Value First (Working Backwards) *(Approved — Gate 2)*

### Outcome Headline
> Kubernetes platform teams prevent 100% of unsigned, untrusted, or misconfigured deployments from reaching production by enforcing Checkov pre-merge IaC scanning, keyless GitHub OIDC Cosign digest signing with attached SPDX SBOMs, and Kyverno runtime admission verification, replacing mutable `:latest` image tags and manual security reviews.

### Three Toughest Skeptical FAQs

1. **Q: Why trust keyless OIDC signing over a hardware-backed KMS key (e.g., AWS KMS), and what stops a compromised GitHub Actions workflow from signing malicious code?**  
   **A:** Keyless Cosign eliminates static private key sprawl (zero signing keys stored in GitHub Secrets) by binding each short-lived Fulcio certificate to the exact OIDC `issuer` (`https://token.actions.githubusercontent.com`) and workflow `subject` (`https://github.com/poVvisal/zero-trust-supply-chain/.github/workflows/supply-chain.yml@refs/heads/main`), recorded in the immutable Rekor transparency log. Because Kyverno enforces that exact `subject`, a forked PR or unmerged branch cannot produce an admissible image; securing `main` via branch protection and required PR reviews is called out explicitly as the upstream trust boundary.

2. **Q: Trivy runs at build time, so what catches zero-day CVEs discovered after deployment, and what stops engineers from dumping CVEs into `.trivyignore` to bypass the gate?**  
   **A:** Attaching the SPDX SBOM directly to the `@sha256:...` OCI digest via `cosign attest` allows security teams to query or re-scan deployed image manifests against new CVE feeds without rebuilding containers. Storing `.trivyignore` in Git with mandatory reason and expiration comments (`# CVE-YYYY-NNNN: Reason & expiration date`) puts every risk exception under PR review and Git audit history instead of silent CLI flags, while continuous in-cluster re-scanning (e.g., Trivy Operator) is explicitly scoped as a Day-2 addition outside the 4-hour build.

3. **Q: A 4-hour solo build spanning Terraform, GitHub Actions, Sigstore, and Kubernetes admission control sounds over-scoped—why won't this end up half-working?**  
   **A:** Application and infrastructure surface area are intentionally minimized: a 25-line Go stdlib `/health` server on `distroless:nonroot` (near-zero OS CVEs) and a single `t3.medium` EC2 K3s node with single-replica Kyverno—skipping EKS (~20 min provisioning, \$72/mo), multi-node HA, and complex app logic. Terraform is scoped strictly to a static S3 bucket scanned by Checkov in CI, keeping AWS VPC/IAM debugging off the critical path and preserving a 45-minute Demo Buffer to verify all three security gates live.

---

## 3. Phase B: Fixed-Time, Variable-Scope Plan

### Single End-to-End Vertical Slice
- **Entry Trigger:** `git push origin main` on `poVvisal/zero-trust-supply-chain` containing `app/`, `terraform/`, and `.github/workflows/supply-chain.yml`.
- **Core Processing:**
  1. GitHub Actions runs Checkov against `terraform/` (blocks on misconfigured S3; passes once hardened).
  2. Pipeline builds the Go `distroless:nonroot` container, pushes to `ghcr.io/povvisal/zero-trust-supply-chain`, and captures `steps.build.outputs.digest` (`@sha256:...`).
  3. Pipeline generates `sbom.spdx.json` with Syft, signs the digest via keyless OIDC Cosign, attaches the SPDX SBOM via `cosign attest`, and enforces `trivy image --severity HIGH,CRITICAL --exit-code 1` with `.trivyignore`.
  4. On AWS EC2 `t3.medium` (Ubuntu + K3s), single-replica Kyverno enforces `verifyImages` in namespace `default` against the exact GitHub OIDC `issuer` and `subject`.
- **Observable Output:**
  - Failed Checkov run followed by green pipeline run with logged `@sha256:...` digest and Rekor transparency log entry.
  - `kubectl run rogue --image=nginx:latest` denied by Kyverno admission webhook (`no matching signatures`).
  - `kubectl apply -f k8s/deployment.yaml` (using signed `@sha256:...` digest) starts cleanly and responds `200 {"status":"ok","version":"1.0.0"}` on `GET /health`.
- **Verification Check:** Run `scripts/verify-gates.sh` on the EC2 K3s node (<90 seconds) to execute the rogue pod rejection test, the signed digest admission test, the `/health` check, and `cosign verify-attestation` for the attached SPDX SBOM.

### Explicit No-Gos (Cut to Protect the Deadline)
| Cut Feature / Scope | Why It Is Safe to Cut Now |
| :--- | :--- |
| **AWS EKS cluster provisioning** | EKS takes ~20 min to provision and costs ~\$72/mo; single-node K3s on `t3.medium` runs identical Kubernetes admission webhooks in 60 seconds. |
| **Terraform `apply` for EC2 / VPC / IAM** | Checkov Shift-Left gating is proven via static analysis of `terraform/main.tf` in CI; launching EC2 via AWS Console eliminates VPC/IAM debugging risk. |
| **Kyverno in-cluster SBOM `attestations` policy** | Kyverno `verifyImages` signature check proves runtime cryptographic gating; `cosign verify-attestation` CLI proves the attached SPDX SBOM without JMESPath/predicateType debugging. |
| **Continuous post-deploy CVE scanning (Trivy Operator)** | Build-time Trivy gate + attached SPDX SBOM covers supply-chain intake; runtime re-scanning is a Day-2 operational layer documented in the RFC. |
| **Multi-replica HA Kyverno & cluster-wide namespaces** | Single-replica Kyverno scoped to `namespaces: ["default"]` prevents OOM and `kube-system` lockout while preserving identical admission behavior. |
| **GitOps CD (ArgoCD / Flux) & auto-PR digest bumping** | Manual `kubectl apply -f k8s/deployment.yaml` with the pinned `@sha256:...` digest proves admission enforcement directly in the 4-hour window. |

### Top Technical Rabbit Holes (Resolve Before Polish)
| # | Rabbit Hole / Unknown | Timebox | Success Criterion | Pre-Agreed Fallback | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | **GitHub Actions OIDC + Keyless Cosign & Digest Propagation** (`id-token: write`, lowercase `${GITHUB_REPOSITORY,,}`, Cosign v2+ defaults) | 25 min | `cosign sign --yes` and `cosign attest --yes --type spdx` both succeed against `ghcr.io/povvisal/zero-trust-supply-chain@sha256:...` with a Rekor log entry. | Pin `sigstore/cosign-installer@v3` with explicit `COSIGN_YES=true` and run `cosign verify` in the same workflow step to inspect exact OIDC claims. | `[x]` |
| 2 | **GHCR Package Visibility Default** (GitHub Actions creates new GHCR packages as **private** even on public repos, causing `401 Unauthorized` in K3s and Kyverno) | 10 min | `docker pull ghcr.io/povvisal/zero-trust-supply-chain@sha256:...` succeeds unauthenticated from the EC2 node. | Immediately switch package visibility to **Public** in GitHub → Packages → Package Settings right after the first successful push; if blocked by org policy, create a read-only `regcred` `imagePullSecret`. | `[x]` |
| 3 | **Kyverno `verifyImages` Keyless Policy on K3s** (Helm chart v3+ values, `replicas=1`, exact OIDC `subject` regex/string match, outbound HTTPS to `rekor.sigstore.dev`) | 30 min | `kubectl run rogue --image=nginx:latest` is rejected by Kyverno AND signed `k8s/deployment.yaml` is admitted within 15 seconds. | Verify exact `subject` claim using `cosign verify --certificate-identity-regexp ...` output and match Kyverno `keyless.subject` verbatim; inspect `kubectl -n kyverno logs -l app.kubernetes.io/component=admission-controller`. | `[x]` |

---

## 4. One-Page Lightweight RFC

### Proposed Architecture
A single GitHub repository hosts the Go healthcheck app (`app/`), Terraform IaC (`terraform/`), GitHub Actions pipeline (`.github/workflows/supply-chain.yml`), and Kubernetes manifests (`k8s/`). On every push to `main`, GitHub Actions runs Checkov on `terraform/` first, then builds and pushes an immutable `@sha256:...` digest to GHCR, attaches a Syft SPDX SBOM and keyless Sigstore Cosign signature (logged to Rekor), and enforces a Trivy `HIGH,CRITICAL` CVE gate with `.trivyignore`. At runtime, a single Ubuntu `t3.medium` EC2 instance running K3s and single-replica Kyverno intercepts Pod creation in namespace `default`, verifying the image signature against Rekor and the exact GitHub OIDC `issuer`/`subject` before admitting the pod.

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

### Concrete Alternative Considered
- **Alternative:** AWS EKS cluster paired with AWS KMS-backed Cosign keys (`awskms:///...`) and Amazon ECR.
- **Why Rejected:** EKS adds ~20 minutes of cluster provisioning and ~\$72/month control-plane cost, while KMS signing requires provisioning IAM roles, key policies, and GitHub-to-AWS OIDC federation—adding 60–90 minutes of IAM debugging with no improvement to the core supply-chain verification proof in a 4-hour solo window.

### Honest Trade-Offs
- **Single-node K3s + single-replica Kyverno:** Zero high availability; if the `t3.medium` instance stops or Kyverno restarts, admission calls briefly fail or stall until the pod recovers.
- **Build-time CVE gating only:** Trivy blocks known `HIGH`/`CRITICAL` CVEs at push time, but newly disclosed zero-days after deployment are not automatically re-evaluated without adding a Day-2 in-cluster scanner (e.g., Trivy Operator) querying the attached SPDX SBOM.
- **Namespace-scoped policy & manual branch trust:** Kyverno enforces `namespaces: ["default"]` only (avoiding `kube-system` lockout), and keyless OIDC security depends on GitHub branch protection preventing unauthorized merges to `main`.

### Single Biggest System Bottleneck
- **Bottleneck:** Synchronous external calls from Kyverno's admission webhook to `ghcr.io` (OCI signature/manifest lookup) and `rekor.sigstore.dev` (transparency log verification) on every pod creation in `default`.
- **Trigger Threshold:** Admission webhook timeout (default `10s` in Kubernetes `ValidatingWebhookConfiguration`) or GHCR/Rekor latency spikes >5s under burst pod scheduling (>20 pods/sec on a single Kyverno replica).
- **Detection & Mitigation:** Watch `kubectl -n kyverno logs -l app.kubernetes.io/component=admission-controller` and `kyverno_admission_review_duration_seconds`; mitigate in production by running Kyverno with `replicas >= 3`, enabling signature caching, and mirroring Rekor/OCI metadata or using private Sigstore instances.

---

## 5. Execution Schedule & Persistent Progress Log

> **Ordering Rule:** Phase 1 Scaffold → Phase 2 CI & Rabbit Hole Spikes 1–2 → Phase 3 K3s/Kyverno & Spike 3 → Phase 4 Demo Buffer (final 45 min / 18.75%, zero new features).

### Deliverables Checklist (4-Hour Solo Build)
- [x] **0:00 – 0:45 | Phase 1 — Repo, Go Distroless App & Intentionally Broken IaC:** Create `app/main.go`, `app/go.mod`, `app/Dockerfile` (multi-stage `distroless:nonroot`, `USER 10001:10001`), and `terraform/main.tf` (intentionally unencrypted/public S3 bucket for Checkov test + commented clean fix). Verify local `go build` + `/health`.
- [x] **0:45 – 2:00 | Phase 2 — Supply Chain CI Pipeline (Spikes 1 & 2):** Create `.github/workflows/supply-chain.yml` and `.trivyignore`. Push broken Terraform to verify **Test 1 (Checkov fail)**, apply fix, push again to verify digest build → Syft SPDX SBOM → Cosign keyless sign & attest → Trivy gate (`sha256:6b0be7d80cdf31e89f9a40b1e43e603e4f9a5c8690f7d9aa26203dea6e0812c7`). Flip GHCR package visibility to **Public** (Spike 2).
- [x] **2:00 – 3:15 | Phase 3 — EC2 `t3.medium` K3s + Kyverno Admission Gate (Spike 3):** Launch Ubuntu `t3.medium` EC2, install K3s + Helm + single-replica Kyverno (`admissionController.replicas=1`). Apply `k8s/kyverno-policy.yaml` (`namespaces: ["default"]`, `verifyImages`), update `k8s/deployment.yaml` with exact `@sha256:...` digest, and create `scripts/verify-gates.sh`.
- [x] **3:15 – 4:00 | Phase 4 — Demo Buffer (45 min, Zero New Features):** Run `scripts/verify-gates.sh` twice end-to-end: capture screenshots/logs of (1) Checkov fail → pass, (2) `kubectl run rogue --image=nginx:latest` blocked by Kyverno, (3) signed digest pod running + `/health` `200 OK` + `cosign verify-attestation` SBOM proof. Record 45-sec terminal fallback clip and finalize `README.md`.

### Spike Findings & Dead-Ends Log
| Spike / Topic | Key Discovery or Constraint | Dead End Avoided (Do Not Retry) |
| :--- | :--- | :--- |
| `Phase 2 — trivy-action tag` | `aquasecurity/trivy-action` tags `0.0.1`–`0.34.2` were removed after the March 2026 supply-chain tag compromise; safe releases start at `0.35.0+` (no `v` prefix). | Do not use `trivy-action@0.28.0` or any `<0.35.0` tag. |
| `Phase 2 — checkov-action hang` | `bridgecrewio/checkov-action@v12` (Docker container `checkov:3.4.14`) hangs 3m+ on GitHub runners; installing via `pip` and running `checkov -d terraform/ --framework terraform --compact` finishes in ~20s. | Do not use `bridgecrewio/checkov-action@v12` Docker action. |
| `Phase 3 — Kyverno v1.20 CEL migration` | Kyverno v1.20 removed creation of legacy `kyverno.io/v1 ClusterPolicy` in favor of CEL-native `policies.kyverno.io/v1 ImageValidatingPolicy` (`verifyImageSignatures`). | Do not use legacy `kyverno.io/v1 ClusterPolicy` on Kyverno v1.20+. |

### Session & Decision Log
| Date | Completed | Blockers / Findings | Decisions Made |
| :--- | :--- | :--- | :--- |
| `2026-12-08` | Gate 1 (Intake) & Gate 2 (Phase A Value First) approved | `phasesNidea.md` absent; read `PROJECT.md` and `.agent/AGENT.md`. Local scan found `git`, `docker`, `kubectl`, `go`, `python`. | Full Pipeline docs first before Phase 1 code; DevSecOps interviewer audience; AWS EC2 `t3.medium` + K3s; Terraform static S3 only; Go + distroless; Public repo/GHCR; Kyverno signature-only in `default` namespace. |
| `2026-12-08` | Gate 3 (Phase B RFC), Gate 4 (Phase C Pitch Blueprint), and Phase 1 code completed | Docker Desktop stopped locally; verified `go vet`, `go build`, and `GET /health` directly on compiled binary. | Scaffolded `app/` (Go stdlib + `distroless:nonroot` `USER 10001:10001`), `terraform/main.tf` (active public S3 + commented clean fix), and `.gitignore`. Ready for Phase 2 CI workflow. |
| `2026-12-08` | Phases 2, 3, and 4 completed (`README.md`, CI green, EC2 K3s + Kyverno ready) | Resolved `trivy-action@0.35.0` tag change, `checkov-action` Docker hang (switched to CLI), and 23 Go 1.24 stdlib CVEs (upgraded builder to `golang:1.27-alpine`). | Verified signed digest `sha256:6b0be7d80cdf31e89f9a40b1e43e603e4f9a5c8690f7d9aa26203dea6e0812c7` pinned in `k8s/deployment.yaml`; finalized `README.md` and closed plan. |
