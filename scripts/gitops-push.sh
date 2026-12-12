#!/usr/bin/env bash
# Push a snapshot of this working tree (respecting .gitignore, minus gitops/tenants) to the
# in-cluster Git server as branch main. Tenant files there are only changed by gitops-tenant.sh.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PORT=18092
kubectl -n gitops port-forward svc/gitserver "$PORT:8080" >/dev/null 2>&1 &
PF=$!; trap 'kill $PF 2>/dev/null || true' EXIT
wait_for "git server port-forward" 30 curl -sf "http://localhost:$PORT/healthz"
URL="http://localhost:$PORT/platform.git"

CLONE=.local/gitops-clone
rm -rf "$CLONE"; mkdir -p "$CLONE"
if git ls-remote --exit-code "$URL" main >/dev/null 2>&1; then
  git clone -q "$URL" "$CLONE"
else
  git -C "$CLONE" init -q -b main
  git -C "$CLONE" remote add origin "$URL"
fi
# Copy the tracked and untracked-but-not-ignored files of this repo, keep the clone's tenants.
git ls-files -co --exclude-standard | grep -v '^gitops/tenants/' | grep -v '^proof/' | tar -cf - -T - | tar -xf - -C "$CLONE"
mkdir -p "$CLONE/gitops/tenants"; cp -n gitops/tenants/README.md "$CLONE/gitops/tenants/" 2>/dev/null || true
SRC_SHA="$(git rev-parse --short HEAD)"
cd "$CLONE"
git add -A
if ! git diff --cached --quiet; then
  git -c user.name=platform-bot -c user.email=platform-bot@example.invalid commit -qm "sync platform from $SRC_SHA"
fi
git push -q origin main
log "gitops repo at $(git rev-parse --short HEAD) (in-cluster git server)"
