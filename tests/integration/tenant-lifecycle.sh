#!/usr/bin/env bash
# Integration test on a real cluster with the operator installed (kind locally and in CI, EKS in Phase 2):
# apply a Tenant, wait for Ready, check the four objects, prove reconcile is idempotent
# (delete the quota, the operator puts it back), delete the Tenant and see the finalizer clean up.
set -euo pipefail
NAME="${1:-it-$(date +%s | tail -c 6)}"
NS="tenant-$NAME"
step() { printf '\n== %s\n' "$*"; }

step "apply Tenant $NAME"
cat <<EOF | kubectl apply -f -
apiVersion: platform.example.dev/v1alpha1
kind: Tenant
metadata:
  name: $NAME
spec:
  team: integration
  cpu: 300m
  memory: 256Mi
EOF
kubectl wait "tenant/$NAME" --for=jsonpath='{.status.phase}'=Ready --timeout=240s
kubectl get tenant "$NAME"

step "objects the operator created in $NS"
kubectl get namespace "$NS" --show-labels
kubectl -n "$NS" get resourcequota,networkpolicy,deployment,service
kubectl -n "$NS" describe resourcequota tenant-quota | sed -n '/Resource/,$p'

step "idempotency: delete the quota, the operator recreates it"
kubectl -n "$NS" delete resourcequota tenant-quota --wait=true
for _ in $(seq 1 30); do kubectl -n "$NS" get resourcequota tenant-quota >/dev/null 2>&1 && break; sleep 1; done
kubectl -n "$NS" get resourcequota tenant-quota
kubectl get tenant "$NAME" -o jsonpath='{.metadata.finalizers}{"\n"}'

step "delete the Tenant: the finalizer removes the namespace"
kubectl delete tenant "$NAME" --wait=true --timeout=120s
kubectl wait --for=delete "namespace/$NS" --timeout=180s
if kubectl get namespace "$NS" >/dev/null 2>&1; then echo "FAIL: namespace still there"; exit 1; fi
echo "namespace $NS is gone"
echo "PASS tenant lifecycle"
