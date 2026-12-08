# Pitch Deck Blueprint: Zero-Trust Software Supply Chain Gate

> **Target Audience:** DevSecOps / Cloud Security hiring managers & technical interviewers  
> **Presentation Time / Format:** 5–7 min live technical walkthrough + 3 min Q&A (or async portfolio deck)  
> **Selected Narrative Arc:** Arc A — Attack Contrast → Live 3-Gate Proof → Architecture & Trade-Offs  
> **Slide Count:** 7 slides

---

## 1. Audience Value Map

### Core Audience Priorities
1. **Real enforcement over security theater:** Proves cryptographic blocking (`@sha256:...` digests, keyless OIDC, Kyverno admission webhook) rather than passive CI warnings.
2. **Risk governance & trust boundaries:** Shows explicit control over upstream `main` branch protection, `.trivyignore` expiration tracking, `kube-system` lockout prevention, and zero static secrets.
3. **Pragmatic engineering under constraints:** Demonstrates justified 4-hour trade-offs (`t3.medium` K3s over EKS, single-replica Kyverno, honest Day-2 gaps) instead of over-engineered diagrams.

### Primary Objection (Neutralize Early)
- **Objection:** *"This is another portfolio CI linter that prints warnings—nothing actually stops an unsigned container from running in Kubernetes."*
- **Neutralization Strategy:** Contrast mutable `:latest` tag risk on Slide 2 and execute the **3-Gate Live Proof** (Checkov fail → Kyverno `nginx:latest` denial → signed `@sha256:...` pod admitted) by Slide 4 before diving into architecture.

### Narrative Structure Chosen
- **Arc:** `Attack Contrast → Live 3-Gate Proof → Architecture & Trade-Offs` — Disarms "security theater" skepticism immediately with live blocking proof, then earns technical credibility through honest RFC trade-offs.
- **Slide Flow:** `1. Cover & Stakes Hook` → `2. Before/After Supply Chain Contrast` → `3. Two Gates, Two Jobs` → `4. Live 3-Gate Demo Proof` → `5. End-to-End Architecture & Keyless OIDC` → `6. Trade-Offs, Bottleneck & Governance` → `7. Day-2 Production Roadmap & Close`

---

## 2. Slide-by-Slide Blueprint

### Slide 1: Cover & Stakes Hook
- **Slide Purpose:** Establish the core thesis in 5 seconds and position the repo as real cryptographic enforcement, not a CI demo.
- **Action Title:** `Zero-Trust Supply Chain Gate blocks 100% of unsigned images and insecure IaC before runtime`
- **Core Content:**
  - Enforces immutable `@sha256:...` digests, keyless GitHub OIDC Cosign signatures, SPDX SBOMs, and Kyverno admission control.
  - Built solo in 4 hours on GitHub Actions, GHCR, and single-node K3s (`t3.medium`, ~\$0.04/hr) with zero static secrets.
- **Audience Value:** Signals pragmatic DevSecOps execution and real enforcement from the opening frame.
- **Visual or Demo Hook:** Focal hero metric: `0 Static Keys | 3 Enforced Gates | 100% Digest-Pinned` | **Fallback:** Static title slide (no live dependency).
- **Layout Hint:** `Dark Bookend Cover — focal headline + 1 hero metric bar, zero bullet list`

### Slide 2: Before/After Supply Chain Contrast
- **Slide Purpose:** Prove why traditional tag-based CI scanning fails and what concrete gaps this pipeline closes.
- **Action Title:** `Mutable :latest tags and static signing keys leave Kubernetes clusters open after CI passes`
- **Core Content:**
  - Before: `:latest` tags can be overwritten post-scan; static `cosign.key` secrets leak; CI warnings never stop `kubectl run`.
  - After: CI captures immutable `steps.build.outputs.digest` (`@sha256:...`), signs via short-lived OIDC certs, and blocks unsigned pods at admission.
  - Hardened Go `distroless:nonroot` container (`USER 10001:10001`, ~6 MB) eliminates shell and OS-package CVE noise.
- **Audience Value:** Directly addresses Priority 1 (real enforcement over security theater).
- **Visual or Demo Hook:** 2-column Before/After table comparing Tag-Based CI vs. Digest + Keyless OIDC + Kyverno | **Fallback:** Static rendered table.
- **Layout Hint:** `2-Column Before/After Contrast`

### Slide 3: Two Gates, Two Jobs
- **Slide Purpose:** Show clean separation of responsibilities across pre-merge IaC, CI attestation, and K8s runtime admission.
- **Action Title:** `Checkov kills misconfigured Terraform at commit while Kyverno rejects unsigned pods at runtime`
- **Core Content:**
  - Shift-Left IaC Gate: Checkov scans `terraform/` first and halts CI on unencrypted or public S3 buckets.
  - Build & Attest Stage: Syft outputs `sbom.spdx.json`; Cosign signs the digest and attaches the SBOM via GitHub OIDC + Rekor.
  - CVE & Admission Gates: Trivy enforces `HIGH,CRITICAL` (`--exit-code 1`) with audited `.trivyignore`; Kyverno verifies the exact workflow `subject` in `default`.
- **Audience Value:** Connects security controls directly to concrete pipeline stages and failure boundaries.
- **Visual or Demo Hook:** 3-stage horizontal gate strip with pass/fail red-green badges for Checkov, Trivy/Cosign, and Kyverno | **Fallback:** Static vector strip.
- **Layout Hint:** `3-Step Flow / Timeline Strip`

### Slide 4: Live 3-Gate Demo Proof
- **Slide Purpose:** Neutralize skepticism by proving all three locks actually reject bad inputs and admit verified artifacts.
- **Action Title:** `Three live break-it tests prove Checkov, Kyverno, and Cosign enforce policy end to end`
- **Core Content:**
  - Test 1 (IaC): Push public S3 `terraform/main.tf` → Checkov kills CI → apply fix → pipeline builds and signs `@sha256:...`.
  - Test 2 (Rogue Pod): Run `kubectl run rogue --image=nginx:latest` → Kyverno denies admission (`no matching signatures`).
  - Test 3 (Verified Deploy): Apply `k8s/deployment.yaml` with signed digest → pod starts non-root, serves `/health` `200 OK`, and `cosign verify-attestation` prints the SPDX SBOM.
- **Audience Value:** Delivers undeniable proof of Priority 1 before any architecture discussion.
- **Visual or Demo Hook:** Live terminal running `scripts/verify-gates.sh` on EC2 K3s + GitHub Actions tab showing Checkov fail → pass | **Fallback:** Pre-recorded 45-second terminal clip + 3 static screenshots (Checkov fail log, Kyverno denial error, `/health` + SBOM verification output) captured during the 45-min Demo Buffer.
- **Layout Hint:** `Live Demo Frame + Fallback Box`

### Slide 5: End-to-End Architecture & Keyless OIDC
- **Slide Purpose:** Walk interviewers through the exact cryptographic chain of custody from GitHub OIDC to Rekor and Kyverno.
- **Action Title:** `Keyless OIDC binds every container digest to one GitHub workflow URL in Rekor with zero stored keys`
- **Core Content:**
  - `id-token: write` requests a short-lived Fulcio certificate tied to `poVvisal/zero-trust-supply-chain/.github/workflows/supply-chain.yml@refs/heads/main`.
  - Kyverno's `ClusterPolicy` (`validationFailureAction: Enforce`) validates both `issuer` and exact `subject` against `rekor.sigstore.dev`.
  - Scoped to `namespaces: ["default"]` so K3s system pods (`coredns`, `kyverno`) never risk self-lockout.
- **Audience Value:** Demonstrates deep understanding of Sigstore OIDC mechanics and Kubernetes admission safety (Priority 2).
- **Visual or Demo Hook:** Inline Mermaid architecture diagram from Section 3 highlighting the Rekor + GHCR verification arrows | **Fallback:** Exported SVG/FigJam diagram from Section 3.
- **Layout Hint:** `Split Visual (Left Diagram / Right 3 Key Takeaways)`

### Slide 6: Trade-Offs, Bottleneck & Risk Governance
- **Slide Purpose:** Show senior-level engineering judgment by surfacing limitations, governance rules, and the primary bottleneck unprompted.
- **Action Title:** `Single-node K3s cuts cost by \$72/mo while synchronous Rekor lookups define the scaling ceiling`
- **Core Content:**
  - Rejected EKS + AWS KMS Cosign (~20 min setup, \$72/mo, IAM federation overhead) in favor of `t3.medium` K3s + keyless OIDC.
  - Risk governance: `.trivyignore` lives in Git under PR review with mandatory CVE reason and expiration dates.
  - Bottleneck: Synchronous Kyverno webhook calls to GHCR + Rekor hit the 10s K8s webhook timeout under burst scheduling (>20 pods/sec on 1 replica).
- **Audience Value:** Directly satisfies Priorities 2 & 3 (trust boundaries, risk governance, and pragmatic engineering trade-offs).
- **Visual or Demo Hook:** 3-row Trade-Off & Mitigation matrix (Choice / What Breaks / Production Fix) + red Bottleneck Callout box | **Fallback:** Static table.
- **Layout Hint:** `Risk & Trade-Off Matrix (3-Row Table + Callout)`

### Slide 7: Day-2 Production Roadmap & Close
- **Slide Purpose:** Close with clear Day-2 hardening steps and a direct pointer to the public repository for interviewer review.
- **Action Title:** `Three targeted Day-2 upgrades take this 4-hour gate to production-grade cluster enforcement`
- **Core Content:**
  - High Availability: Scale Kyverno to 3 replicas with signature caching and extend policy cluster-wide (excluding `kube-system` and `kyverno`).
  - Continuous Runtime Visibility: Deploy Trivy Operator to re-scan running pods against new CVEs using the attached SPDX SBOMs.
  - Upstream & Attestation Hardening: Enforce GitHub branch protection on `main` and add Kyverno `attestations` checks for SPDX predicates.
- **Audience Value:** Leaves hiring managers confident the candidate knows how to evolve an MVP into production security infrastructure.
- **Visual or Demo Hook:** Public repo URL (`github.com/poVvisal/zero-trust-supply-chain`) + 3-column Day-2 upgrade cards | **Fallback:** Static closing slide.
- **Layout Hint:** `Dark Bookend Closer — 3-Column Roadmap + Repo Link`

---

## 3. Architecture & Flow Diagrams (Render-Ready)

### End-to-End Supply Chain Gate (`flowchart LR` — 9 Nodes)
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
*Handoff note:* Direction `LR`, 3 logical tiers (CI Shift-Left & Build → Registry & Sigstore Transparency → K3s Runtime Admission). Highlight the two arrows entering `KYV` (`GHCR --> KYV` and `REK --> KYV`) in accent color as the single biggest system bottleneck.

### Keyless OIDC Signing & Admission Handshake (`sequenceDiagram`)
```mermaid
sequenceDiagram
    participant GHA as GitHub Actions (main)
    participant SIG as Fulcio & Rekor
    participant REG as GHCR (@sha256)
    participant KYV as Kyverno (K3s default)

    GHA->>REG: Push distroless image & capture @sha256 digest
    GHA->>SIG: Present OIDC JWT (issuer + workflow subject)
    SIG-->>GHA: Issue short-lived cert & log entry in Rekor
    GHA->>REG: Attach Cosign signature + SPDX SBOM attestation
    KYV->>REG: Fetch digest signature on Pod creation
    KYV->>SIG: Verify cert issuer, exact subject & Rekor log
    KYV-->>KYV: Admit signed pod / Deny unsigned rogue pod
```

---

## 4. Downstream Rendering Handoff Guide

Hand off `docs/plan/pitch-blueprint.md` directly to a compatible installed companion skill or external renderer:
- **Figma Slide Deck:** `/figma-slide-designer` (pass `docs/plan/pitch-blueprint.md` as the approved brief; keep Action Titles verbatim)
- **FigJam Architecture Diagrams:** `figma-generate-diagram` (pass the Section 3 Mermaid blocks)
- **Web / HTML Deck or Demo UI:** `frontend-design` or `impeccable` (plus `images-search` for slide visuals)
- **External Renderers:** `pptx`, `frontend-slides`, `drawio-skill`, `diagram-design`, or Marp

> **Handoff Prompt:**  
> Render `docs/plan/pitch-blueprint.md` into `[Figma slides / HTML deck / .pptx / FigJam or .drawio diagrams]`.  
> Follow these rules strictly:  
> 1. Use every **Action Title** verbatim as the slide headline (36–44pt bold, never decorative underlines).  
> 2. Follow each slide's **Layout Hint** so no two consecutive slides share the same layout.  
> 3. Use dark bookends for Cover (Slide 1) and Closing (Slide 7), clean light backgrounds for interior content slides (Slides 2–6), and 1 dominant visual anchor per slide.  
> 4. Keep body copy to the 3–4 bullets listed (14–16pt, left-aligned, ≥0.5 in margins).  
> 5. Convert the Mermaid blocks in Section 3 into clean vector/SVG/FigJam/draw.io diagrams with zero overlapping labels, highlighting the `GHCR --> KYV` and `REK --> KYV` bottleneck arrows in accent color.
