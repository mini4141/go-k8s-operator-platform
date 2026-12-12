#!/usr/bin/env bash
# Install the platform on the current cluster (kind or EKS): Istio, Prometheus, Grafana, Loki,
# the in-cluster Git server, ArgoCD and the root app of apps. ArgoCD then delivers the operator,
# the API, the MCP server, the mesh config and the tenants.
#   IMAGE_REGISTRY=... IMAGE_TAG=... [ROOT_APP_VALUES=file] scripts/bootstrap.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
: "${IMAGE_REGISTRY:?}" "${IMAGE_TAG:?}"
ISTIO_VERSION=1.30.9
ARGOCD_CHART=10.20.9 PROMETHEUS_CHART=31.2.0 GRAFANA_CHART=10.5.15

helm repo add argo https://argoproj.github.io/argo-helm >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

log "namespaces"
for ns in istio-system monitoring argocd; do kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f - >/dev/null; done
kubectl label namespace monitoring platform.example.dev/role=monitoring --overwrite >/dev/null

log "istio $ISTIO_VERSION"
helm upgrade --install istio-base oci://gcr.io/istio-release/charts/base --version "$ISTIO_VERSION" -n istio-system --wait >/dev/null
helm upgrade --install istiod oci://gcr.io/istio-release/charts/istiod --version "$ISTIO_VERSION" -n istio-system \
  -f gitops/bootstrap/istiod-values.yaml --wait --timeout 6m >/dev/null

log "prometheus, grafana, loki, promtail"
helm upgrade --install prometheus prometheus-community/prometheus --version "$PROMETHEUS_CHART" -n monitoring \
  -f observability/prometheus-values.yaml >/dev/null
helm upgrade --install grafana grafana/grafana --version "$GRAFANA_CHART" -n monitoring \
  -f observability/grafana-values.yaml --set-file "dashboards.default.tenants.json=observability/grafana/tenants.json" >/dev/null
kubectl apply -k observability/logging >/dev/null

log "git server"
sed "s|IMAGE|$IMAGE_REGISTRY/gitserver:$IMAGE_TAG|" gitops/bootstrap/gitserver.yaml | kubectl apply -f - >/dev/null
kubectl -n gitops rollout status deploy/gitserver --timeout 180s >/dev/null
bash scripts/gitops-push.sh

log "argocd"
helm upgrade --install argocd argo/argo-cd --version "$ARGOCD_CHART" -n argocd -f gitops/bootstrap/argocd-values.yaml --wait --timeout 8m >/dev/null

log "root application (app of apps)"
cat > .local/root-app.yaml <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: platform
  namespace: argocd
spec:
  project: default
  source:
    repoURL: http://gitserver.gitops.svc.cluster.local:8080/platform.git
    targetRevision: main
    path: gitops/apps
    helm:
      valuesObject:
        imageRegistry: "$IMAGE_REGISTRY"
        imageTag: "$IMAGE_TAG"
        aws:
          region: "${AWS_REGION:-ap-southeast-2}"
          exportBucket: "${EXPORT_BUCKET:-tenant-exports}"
          s3Endpoint: "${S3_ENDPOINT:-}"
          irsaRoleArn: "${IRSA_ROLE_ARN:-}"
          localAccessKey: "${LOCAL_ACCESS_KEY:-}"
  destination: {server: https://kubernetes.default.svc, namespace: argocd}
  syncPolicy:
    automated: {prune: true, selfHeal: true}
EOF
kubectl apply -f .local/root-app.yaml >/dev/null

log "waiting for ArgoCD to sync every application"
for _ in $(seq 1 120); do
  status="$(kubectl -n argocd get applications -o jsonpath='{range .items[*]}{.metadata.name}={.status.sync.status}/{.status.health.status} {end}' 2>/dev/null)"
  n="$(wc -w <<<"$status")"
  if [ "$n" -ge 5 ] && ! grep -qvE '=Synced/Healthy$' <(tr ' ' '\n' <<<"$status" | sed '/^$/d'); then break; fi
  sleep 5
done
log "applications: $status"
kubectl -n platform rollout status deploy/platform-api --timeout 180s >/dev/null
kubectl -n monitoring rollout status deploy/grafana --timeout 180s >/dev/null
log "platform ready"
