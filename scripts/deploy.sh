#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../terraform"
echo "[deploy] Initializing Terraform..."
terraform init
echo "[deploy] Applying Gatekeeper..."
terraform apply -auto-approve
echo "[deploy] Waiting for Gatekeeper pods..."
kubectl wait --for=condition=Ready pods -l control-plane=controller-manager -n gatekeeper-system --timeout=120s || true
echo "[deploy] Applying policy templates..."
kubectl apply -f "$(dirname "${BASH_SOURCE[0]}")/../policies/templates/"
sleep 5
echo "[deploy] Applying constraints..."
kubectl apply -f "$(dirname "${BASH_SOURCE[0]}")/../policies/constraints/"
echo ""
echo "Gatekeeper deployed with policies."
echo "Test: kubectl apply -f tests/privileged-pod.yaml (should be rejected)"
echo "Test: kubectl apply -f tests/compliant-pod.yaml (should succeed)"
