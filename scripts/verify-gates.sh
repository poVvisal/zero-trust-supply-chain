#!/usr/bin/env bash
set -euo pipefail

IMAGE_DIGEST="ghcr.io/povvisal/zero-trust-supply-chain@sha256:6b0be7d80cdf31e89f9a40b1e43e603e4f9a5c8690f7d9aa26203dea6e0812c7"
OIDC_ISSUER="https://token.actions.githubusercontent.com"
OIDC_SUBJECT="https://github.com/poVvisal/zero-trust-supply-chain/.github/workflows/supply-chain.yml@refs/heads/main"

echo "=================================================================="
echo " STEP 1: Apply Kyverno ImageValidatingPolicy (Deny in default namespace)"
echo "=================================================================="
kubectl apply -f k8s/kyverno-policy.yaml
kubectl get imagevalidatingpolicy verify-zero-trust-supply-chain

echo ""
echo "=================================================================="
echo " TEST 2 (Negative): Attempt to deploy unsigned rogue pod (nginx:latest)"
echo " Expected: DENIED by Kyverno admission webhook"
echo "=================================================================="
set +e
kubectl run rogue --image=nginx:latest --namespace=default
ROGUE_EXIT=$?
set -e

if [ "$ROGUE_EXIT" -eq 0 ]; then
  echo "FAIL: Rogue unsigned pod was NOT blocked!" >&2
  kubectl delete pod rogue --namespace=default --ignore-not-found
  exit 1
else
  echo "PASS: Kyverno blocked unsigned rogue pod (exit code: $ROGUE_EXIT)."
fi

echo ""
echo "=================================================================="
echo " TEST 3 (Positive): Deploy signed immutable digest (k8s/deployment.yaml)"
echo " Expected: ADMITTED & Running as non-root UID 10001"
echo "=================================================================="
kubectl apply -f k8s/deployment.yaml
kubectl rollout status deployment/zero-trust-demo --namespace=default --timeout=120s
kubectl get pods -l app=zero-trust-demo --namespace=default -o wide

echo ""
echo "=== Probing GET /health via ClusterIP ==="
SVC_IP=$(kubectl get svc zero-trust-demo --namespace=default -o jsonpath='{.spec.clusterIP}')
curl -fsS "http://${SVC_IP}:8080/health"
echo ""

echo ""
echo "=================================================================="
echo " BONUS PROOF: Verify attached SPDX SBOM attestation via Cosign"
echo "=================================================================="
cosign verify-attestation "${IMAGE_DIGEST}" \
  --type spdxjson \
  --certificate-oidc-issuer "${OIDC_ISSUER}" \
  --certificate-identity "${OIDC_SUBJECT}" | head -c 400
echo ""
echo "..."
echo "ALL ZERO-TRUST GATES VERIFIED."
