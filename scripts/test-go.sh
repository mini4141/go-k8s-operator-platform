#!/usr/bin/env bash
# Go layers: vet, unit tests, envtest reconciler test, MCP tool smoke test.
#   scripts/test-go.sh <out dir>     writes go-test.txt and junit-go.xml there
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
OUT="${1:-proof/phase1-local/tests}"
mkdir -p "$OUT"
REL="$(realpath --relative-to="$ROOT" "$OUT" 2>/dev/null || echo "$OUT")"
ENVTEST_K8S="${ENVTEST_K8S:-1.35.x}"

if [ "${IN_CI:-}" = 1 ]; then   # GitHub Actions has Go on the runner
  run() { sh -c "$1"; }
else
  run() { GORUN_ARGS="--mount type=volume,src=gkop-envtest,dst=/envtest,volume-label=$LABEL" gorun sh -c "$1"; }
fi

run "set -e
  BIN=\${ENVTEST_DIR:-/envtest}
  export KUBEBUILDER_ASSETS=\$(go run sigs.k8s.io/controller-runtime/tools/setup-envtest@release-0.25 use $ENVTEST_K8S --bin-dir \$BIN -p path)
  go vet ./...
  go run gotest.tools/gotestsum@v1.13.0 --format testname --junitfile $REL/junit-go.xml -- -count=1 ./... 2>&1 | tee $REL/go-test.txt
  echo '--- envtest reconciler test (verbose)' >> $REL/go-test.txt
  go test -count=1 -v -run TestReconcileCreatesAndDeletes ./operator/controllers/ 2>&1 | grep -E '^(=== RUN|--- |    tenant_controller_test|ok|FAIL)' | tee -a $REL/go-test.txt
  echo '--- MCP tool smoke test (verbose)' >> $REL/go-test.txt
  go test -count=1 -v ./mcp/... 2>&1 | grep -E '^(=== RUN|--- |ok|FAIL)' | tee -a $REL/go-test.txt"
grep -q '^FAIL' "$OUT/go-test.txt" && { echo "go tests failed" >&2; exit 1; }
log "go tests passed ($OUT/go-test.txt)"
