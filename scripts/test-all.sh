#!/usr/bin/env bash
# Every local test layer. Needs the local platform (scripts/dev-up.sh) for the kind layers.
#   scripts/test-all.sh [out dir]      default proof/phase1-local/tests
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
OUT="${1:-proof/phase1-local/tests}"
mkdir -p "$OUT"
status=0
layer() { # name, command...
  local name="$1"; shift
  log "layer: $name"
  if "$@" > "$OUT/$name.txt" 2>&1; then echo "PASS $name"; else echo "FAIL $name (see $OUT/$name.txt)"; status=1; fi
}

log "layer: go (vet, unit, envtest, MCP smoke)"
bash scripts/test-go.sh "$OUT" >/dev/null && echo "PASS go" || { echo "FAIL go"; status=1; }
layer helm-lint helm lint charts/tenant-operator charts/platform-api gitops/apps
layer static-checks sh -c 'for f in scripts/*.sh tests/integration/*.sh; do bash -n "$f" || exit 1; done; echo "bash -n: ok";
  terraform fmt -check -recursive infra && echo "terraform fmt: ok";
  kubectl kustomize mesh >/dev/null && kubectl kustomize observability/logging >/dev/null && echo "kustomize build: ok"'

if kubectl get crd tenants.platform.example.dev >/dev/null 2>&1; then
  layer kind-integration bash tests/integration/tenant-lifecycle.sh it-local
  bash scripts/pf.sh start
  layer mcp-agent bash scripts/agent.sh it-agent qa
  bash scripts/pf.sh stop
  kubectl delete tenant it-agent --wait=true >/dev/null 2>&1 || true
else
  echo "SKIP kind layers: no local platform (run scripts/dev-up.sh)"; status=1
fi
[ "$status" = 0 ] && log "all layers green" || log "some layers failed"
exit "$status"
