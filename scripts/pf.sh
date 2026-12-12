#!/usr/bin/env bash
# Port-forwards to the UIs and services. They listen on all interfaces so the screenshot
# container reaches them as host.docker.internal. Only stops what it started (pid file).
#   scripts/pf.sh start | stop
#   ArgoCD :18080  Grafana :13000  Prometheus :19090  MCP :18090  API :18091
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PIDS=.local/pf.pids
stop() {
  if [ -f "$PIDS" ]; then while read -r pid; do kill "$pid" 2>/dev/null || true; done < "$PIDS"; rm -f "$PIDS"; fi
}
case "${1:?start or stop}" in
  start)
    stop; mkdir -p .local
    for spec in argocd:argocd-server:80:18080 monitoring:grafana:80:13000 monitoring:prometheus-server:80:19090 \
                platform:platform-mcp:80:18090 platform:platform-api:80:18091; do
      IFS=: read -r ns svc port local_port <<<"$spec"
      kubectl -n "$ns" port-forward --address 0.0.0.0 "svc/$svc" "$local_port:$port" >/dev/null 2>&1 &
      echo $! >> "$PIDS"
    done
    wait_for "port-forwards" 30 curl -sf http://localhost:18090/healthz ;;
  stop) stop ;;
esac
