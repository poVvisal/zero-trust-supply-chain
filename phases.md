# 4-Hour Hands-On Lab: Supply Chain Security with Sigstore, Kyverno & K3s

| Time | Goal | Actionable Focus |
|------|------|------------------|
| **0:00 – 0:45** | IaC & Repo Setup | Init repo, add small Go/Python app, basic non-root Dockerfile, Terraform with intentional flaw. Configure Checkov job in `.github/workflows/`. |
| **0:45 – 1:30** | Build & Digest Push | Set up GHCR login in CI. Build image, push, extract digest. Add Syft SBOM generation. |
| **1:30 – 2:15** | Cosign Keyless Signing | Add Cosign setup to CI. Enable `id-token: write` permissions. Run `cosign sign` & `cosign attest`. Add Trivy scan. |
| **2:15 – 3:15** | AWS EC2 & K3s Setup | Launch EC2 Ubuntu instance. Install K3s via curl (`curl -sfL https://get.k3s.io \| sh -`). Install Helm, then Kyverno. |
| **3:15 – 3:45** | Deploy Kyverno Policy | Apply the ClusterPolicy matching your GitHub workflow issuer. Set up secret access to GHCR if needed. |
| **3:45 – 4:00** | Demonstrate & Break | **Test 1:** Deploy signed image → ✅ Success.<br>**Test 2:** Deploy `nginx:latest` → ❌ Blocked.<br>📸 Take screenshots for your README! |
