#!/usr/bin/env bash
# Demo data so the platform never starts empty: one tenant created through the REST API.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
kubectl -n platform exec deploy/platform-mcp -c istio-proxy -- \
  curl -s -X POST -H 'Content-Type: application/json' -d '{"name":"demo","team":"platform","cpu":"250m","memory":"256Mi"}' \
  http://platform-api.platform.svc.cluster.local/tenants || true
echo
kubectl wait tenant/demo --for=jsonpath='{.status.phase}'=Ready --timeout=180s
