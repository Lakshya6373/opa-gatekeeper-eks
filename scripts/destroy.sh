#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../terraform"
echo "[destroy] Removing constraints..."
kubectl delete -f "$(dirname "${BASH_SOURCE[0]}")/../policies/constraints/" --ignore-not-found
echo "[destroy] Removing templates..."
kubectl delete -f "$(dirname "${BASH_SOURCE[0]}")/../policies/templates/" --ignore-not-found
sleep 5
echo "[destroy] Destroying Terraform resources..."
terraform destroy -auto-approve
echo "[destroy] Gatekeeper removed."
