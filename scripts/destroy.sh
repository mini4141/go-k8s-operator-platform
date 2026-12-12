#!/usr/bin/env bash
# Phase 3: remove what would block terraform destroy, then destroy everything. Safe to re-run.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source scripts/cloud-lib.sh
aws_check
if [ -f "$KUBECONFIG" ] && kubectl get nodes --request-timeout=15s >/dev/null 2>&1; then
  log "cluster cleanup: tenants, ArgoCD applications, LoadBalancer services"
  kubectl delete tenants --all --wait=true --timeout=180s || true
  kubectl -n argocd delete applications --all --wait=false || true
  kubectl get svc -A -o jsonpath='{range .items[?(@.spec.type=="LoadBalancer")]}{.metadata.namespace} {.metadata.name}{"\n"}{end}' |
    while read -r ns name; do [ -n "$ns" ] && kubectl -n "$ns" delete svc "$name" --wait=true; done
  kubectl -n monitoring scale deploy --all --replicas=0 || true
fi
if [ -n "${ECR_PREFIX:-}" ]; then
  log "empty ECR repositories"
  for repo in tenant-operator platform-api platform-mcp tenant-app gitserver; do
    ids="$(aws ecr list-images --repository-name "go-k8s-operator-platform/$repo" --query 'imageIds[*]' --output json 2>/dev/null || echo '[]')"
    [ "$ids" != "[]" ] && aws ecr batch-delete-image --repository-name "go-k8s-operator-platform/$repo" --image-ids "$ids" >/dev/null 2>&1 || true
  done
fi
if [ -n "${EXPORT_BUCKET:-}" ]; then
  log "empty the export bucket"
  aws s3 rm "s3://$EXPORT_BUCKET" --recursive >/dev/null 2>&1 || true
fi
log "terraform destroy"
terraform -chdir=infra init -input=false >/dev/null
terraform -chdir=infra destroy -input=false -auto-approve
[ -n "${ECR_REGISTRY:-}" ] && docker logout "$ECR_REGISTRY" >/dev/null 2>&1 || true
docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '\.dkr\.ecr\..*/go-k8s-operator-platform/' | xargs -r docker image rm >/dev/null 2>&1 || true
rm -f "$KUBECONFIG"
log "destroy finished"
