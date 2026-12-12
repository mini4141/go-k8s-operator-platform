#!/usr/bin/env bash
# The GitOps demo: commit a Tenant to the gitops path (or remove it) and let ArgoCD do the rest.
#   scripts/gitops-tenant.sh add team-alpha      copies gitops/examples/team-alpha.yaml into gitops/tenants/
#   scripts/gitops-tenant.sh remove team-alpha
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
ACTION="${1:?add or remove}"; NAME="${2:?tenant name}"
PORT=18093
kubectl -n gitops port-forward svc/gitserver "$PORT:8080" >/dev/null 2>&1 &
PF=$!; trap 'kill $PF 2>/dev/null || true' EXIT
wait_for "git server port-forward" 30 curl -sf "http://localhost:$PORT/healthz"
CLONE=.local/tenant-clone
rm -rf "$CLONE"; git clone -q "http://localhost:$PORT/platform.git" "$CLONE"
cd "$CLONE"
G() { git -c user.name=platform-dev -c user.email=platform-dev@example.invalid "$@"; }
case "$ACTION" in
  add) cp "$ROOT/gitops/examples/$NAME.yaml" "gitops/tenants/$NAME.yaml"; G add "gitops/tenants/$NAME.yaml"; G commit -qm "feat: add tenant $NAME" ;;
  remove) G rm -q "gitops/tenants/$NAME.yaml"; G commit -qm "chore: remove tenant $NAME" ;;
esac
git push -q origin main
git log --oneline -1 --stat | cat
cd "$ROOT"
# Ask ArgoCD to look now instead of waiting for the next poll.
kubectl -n argocd annotate application tenants argocd.argoproj.io/refresh=normal --overwrite >/dev/null
