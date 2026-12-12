#!/usr/bin/env bash
# Shared helpers. Source from other scripts.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT
cd "$ROOT"
[ -f .env ] || cp .env.example .env
# .env gives defaults only: variables already set by the caller (deploy.sh) win.
while IFS='=' read -r k v; do
  case "$k" in ''|\#*) continue ;; esac
  [ -z "${!k:-}" ] && export "$k=$v"
done < .env

export PROJECT=go-k8s-operator-platform
export CLUSTER="${CLUSTER:-gkop}"                       # kind cluster name
export REGISTRY_NAME=gkop-registry REGISTRY_PORT="${REGISTRY_PORT:-5001}"
export GO_IMAGE="${GO_IMAGE:-golang:1.27.5-bookworm}"
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'     # keep container paths untouched under Git Bash
# Everything this project downloads stays under .local (removed at cleanup).
export HELM_CACHE_HOME="$ROOT/.local/helm/cache" HELM_CONFIG_HOME="$ROOT/.local/helm/config" HELM_DATA_HOME="$ROOT/.local/helm/data"
export KUBECONFIG="${KUBECONFIG_OVERRIDE:-$ROOT/.local/kubeconfig-kind}"
export LABEL="project=$PROJECT"

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }
# Windows path for docker bind mounts and Windows CLIs under Git Bash, unchanged on Linux.
winpath() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }
[ -n "${KUBECONFIG_OVERRIDE:-}" ] || export KUBECONFIG="$(winpath "$KUBECONFIG")"
wait_for() { # description, tries (2 s apart), command...
  local what="$1" tries="$2"; shift 2
  for _ in $(seq 1 "$tries"); do "$@" >/dev/null 2>&1 && return 0; sleep 2; done
  echo "timeout waiting for $what" >&2; return 1
}
# Go in a container. Module and build caches live in labelled Docker volumes.
gorun() {
  docker run --rm -v "$(winpath "$ROOT"):/src" -w /src \
    --mount "type=volume,src=gkop-gomod,dst=/go/pkg/mod,volume-label=$LABEL" \
    --mount "type=volume,src=gkop-gocache,dst=/root/.cache,volume-label=$LABEL" \
    -e GOFLAGS=-buildvcs=false ${GORUN_ARGS:-} "$GO_IMAGE" "$@"
}
# Cloud scripts replace this with a real redaction filter.
redact() { cat; }
