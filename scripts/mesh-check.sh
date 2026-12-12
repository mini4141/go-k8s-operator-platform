#!/usr/bin/env bash
# Istio proof: strict mTLS between the API and a tenant, and the 80/20 canary route.
#   scripts/mesh-check.sh <tenant>     prints a report; exits non-zero if a check fails
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
TENANT="${1:-demo}"
NS="tenant-$TENANT"
fail=0

echo "== PeerAuthentication (mesh-wide)"
kubectl get peerauthentication -A
echo
echo "== 1. API (in the mesh) calls the tenant workload: the request arrives over mutual TLS"
echo "   The workload echoes X-Forwarded-Client-Cert, which the receiving sidecar only sets for mTLS peers."
out="$(kubectl -n platform exec deploy/platform-mcp -c istio-proxy -- curl -s "http://platform-api.platform.svc.cluster.local/tenants/$TENANT/ping")"
echo "$out" | python -m json.tool
echo "$out" | grep -q '"mtls": true' || { echo "FAIL: no mTLS identity seen"; fail=1; }
echo "$out" | grep -q 'spiffe://cluster.local/ns/platform/sa/platform-api' || { echo "FAIL: peer is not the API identity"; fail=1; }

echo
echo "== 2. A pod without a sidecar, in the platform namespace (allowed by the network policy), sends plain text"
echo "   to the same workload: STRICT mTLS rejects it"
kubectl delete pod mesh-outsider -n platform --ignore-not-found >/dev/null
if kubectl run mesh-outsider -n platform --labels=sidecar.istio.io/inject=false --rm -i --restart=Never --image=curlimages/curl:8.24.0 --quiet -- \
     curl -s -m 5 -o /dev/null -w '%{http_code}\n' "http://app.$NS.svc.cluster.local/" 2>&1; then
  echo "FAIL: plaintext request was accepted"; fail=1
else
  echo "plaintext request failed (connection reset by the tenant sidecar), as expected"
fi

echo
echo "== 3. Canary route: 50 calls from the MCP pod's sidecar to the API, counted by X-Api-Version"
kubectl get virtualservice,destinationrule -n platform
kubectl -n platform exec deploy/platform-mcp -c istio-proxy -- sh -c \
  'for i in $(seq 1 50); do curl -s -o /dev/null -D - http://platform-api.platform.svc.cluster.local/healthz | grep -i "^x-api-version"; done' |
  tr -d '\r' | awk '{print $2}' | sort | uniq -c | tee .local/canary-count.txt
canary="$(awk '$2=="canary"{print $1}' .local/canary-count.txt)"
[ "${canary:-0}" -ge 2 ] && [ "${canary:-0}" -le 25 ] || { echo "FAIL: canary share out of range"; fail=1; }

echo
[ "$fail" = 0 ] && echo "PASS mesh checks" || { echo "FAIL mesh checks"; exit 1; }
