#!/usr/bin/env bash
# Stop the local platform: port-forwards, kind cluster, registry container.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
bash scripts/pf.sh stop || true
kind delete cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG" 2>/dev/null || true
docker rm -f "$REGISTRY_NAME" >/dev/null 2>&1 || true
log "local platform stopped"
