#!/usr/bin/env bash
set -euo pipefail

echo "=== [1/4] Installing K3s (single-node) ==="
curl -sfL https://get.k3s.io | sh -

mkdir -p "$HOME/.kube"
sudo cp /etc/rancher/k3s/k3s.yaml "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"
export KUBECONFIG="$HOME/.kube/config"
if ! grep -q "KUBECONFIG=" "$HOME/.bashrc"; then
  echo 'export KUBECONFIG="$HOME/.kube/config"' >> "$HOME/.bashrc"
fi

echo "=== Waiting for K3s node Ready ==="
kubectl wait --for=condition=Ready node --all --timeout=120s

echo "=== [2/4] Installing Helm 3 ==="
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

echo "=== [3/4] Installing Kyverno (single-replica mode) ==="
helm repo add kyverno https://kyverno.github.io/kyverno/
helm repo update
helm upgrade --install kyverno kyverno/kyverno \
  --namespace kyverno \
  --create-namespace \
  --set admissionController.replicas=1 \
  --set backgroundController.replicas=1 \
  --set cleanupController.replicas=1 \
  --set reportsController.replicas=1 \
  --wait \
  --timeout 5m

echo "=== [4/4] Installing Cosign CLI (for SBOM attestation verification) ==="
COSIGN_VERSION="v2.4.1"
curl -sSfL "https://github.com/sigstore/cosign/releases/download/${COSIGN_VERSION}/cosign-linux-amd64" -o /tmp/cosign
chmod +x /tmp/cosign
sudo mv /tmp/cosign /usr/local/bin/cosign
cosign version

echo ""
echo "=== Cluster & Kyverno Ready ==="
kubectl get nodes
kubectl -n kyverno get pods
