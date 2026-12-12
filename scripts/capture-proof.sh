#!/usr/bin/env bash
# Capture proof from the running platform, never by hand. Runs the demo story end to end.
#   scripts/capture-proof.sh phase1-local   needs scripts/dev-up.sh
#   scripts/capture-proof.sh phase2-cloud   needs scripts/deploy.sh (sources the cloud settings)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PHASE="${1:?phase1-local or phase2-cloud}"
P="proof/$PHASE"
mkdir -p "$P/logs" "$P/screenshots" "$P/tests"
PREFIX=""
if [ "$PHASE" = phase2-cloud ]; then
  source scripts/cloud-lib.sh
  PREFIX="cloud-"
fi
H=http://host.docker.internal
trap 'bash scripts/pf.sh stop' EXIT
bash scripts/pf.sh start
api() { kubectl -n platform exec deploy/mesh-client -c curl -- curl -s "$@"; }

echo "== 1. GitOps: commit a Tenant to the gitops path, ArgoCD syncs it, the operator builds it"
{
  echo "# $(date -u +%FT%TZ) commit gitops/tenants/team-alpha.yaml to the in-cluster Git repo"
  bash scripts/gitops-tenant.sh add team-alpha
  echo; echo "# ArgoCD picks up the commit (no kubectl apply)"
  for _ in $(seq 1 60); do kubectl get tenant team-alpha >/dev/null 2>&1 && break; sleep 2; done
  kubectl -n argocd get application tenants -o jsonpath='tenants app: sync={.status.sync.status} health={.status.health.status} revision={.status.sync.revision}{"\n"}'
  kubectl -n argocd get application tenants -o jsonpath='{range .status.resources[*]}  synced resource: {.kind}/{.name} {.status}{"\n"}{end}'
  kubectl wait tenant/team-alpha --for=jsonpath='{.status.phase}'=Ready --timeout=240s
  echo; kubectl get tenants
  echo; echo "# objects created by the operator"
  kubectl get ns tenant-team-alpha --show-labels
  kubectl -n tenant-team-alpha get resourcequota,networkpolicy,deployment,service,pods
  echo; echo "# all ArgoCD applications"
  kubectl -n argocd get applications
} 2>&1 | redact | tee "$P/logs/${PREFIX}gitops-sync.txt"

echo "== 2. MCP: the scripted agent creates a second tenant and reads its status"
MCP_URL=http://localhost:18090/mcp bash scripts/agent.sh team-beta search 2>&1 | redact | tee "$P/logs/${PREFIX}mcp-session.txt"

echo "== 3. traffic through the mesh, S3 export"
for t in team-alpha team-beta demo; do for _ in $(seq 1 15); do api -o /dev/null "http://platform-api.platform.svc.cluster.local/tenants/$t/ping"; done; done
{
  echo "# POST /tenants/team-alpha/export (the API writes a snapshot to the export bucket)"
  api -X POST http://platform-api.platform.svc.cluster.local/tenants/team-alpha/export; echo
  if [ "$PHASE" = phase1-local ]; then
    echo "# read it back from the S3 stand-in"
    api "http://s3.storage.svc.cluster.local:9090/tenant-exports/tenants/team-alpha.json"; echo
  else
    echo "# the API pod has no static keys: the SDK uses the IRSA web identity token"
    kubectl -n platform get sa platform-api -o jsonpath='service account annotation: {.metadata.annotations.eks\.amazonaws\.com/role-arn}{"\n"}'
    kubectl -n platform get pod -l app=platform-api,version=stable -o jsonpath='{range .items[0].spec.containers[0].env[*]}{.name}{"\n"}{end}' | grep -E 'AWS_(ROLE_ARN|WEB_IDENTITY)' || true
    echo "# read it back from S3 with the deployer profile"
    aws s3 ls "s3://$EXPORT_BUCKET/tenants/" --profile deployer --region "$AWS_REGION"
    aws s3 cp "s3://$EXPORT_BUCKET/tenants/team-alpha.json" - --profile deployer --region "$AWS_REGION"
  fi
} 2>&1 | redact | tee "$P/logs/${PREFIX}s3-export.txt"

echo "== 4. Istio: strict mTLS and the canary route"
bash scripts/mesh-check.sh team-alpha 2>&1 | redact | tee "$P/logs/${PREFIX}istio-mtls.txt"

echo "== 5. metrics and screenshots (dashboard shows the tenant count after the GitOps and MCP steps)"
sleep 30
curl -s "http://localhost:19090/api/v1/query?query=tenants_total" | python -m json.tool | redact > "$P/logs/${PREFIX}prometheus-tenants.txt"
G="$H:13000/d/tenants/tenant-platform?orgId=1&from=now-30m&to=now&kiosk"
bash scripts/playwright.sh "$ROOT/$P/screenshots" "[
  {\"url\":\"$H:18080/applications\",\"out\":\"${PREFIX}01-argocd.png\",\"wait\":5000},
  {\"url\":\"$H:18080/applications/argocd/tenants?view=tree\",\"out\":\"${PREFIX}01b-argocd-tenants.png\",\"wait\":5000},
  {\"url\":\"$G\",\"out\":\"${PREFIX}02-grafana.png\",\"wait\":9000},
  {\"url\":\"$H:19090/query?g0.expr=tenants_total&g0.tab=table\",\"out\":\"${PREFIX}04-prometheus.png\",\"wait\":4000}
]"

echo "== 6. delete: remove the Tenant from Git, ArgoCD prunes it, the finalizer removes the namespace"
{
  bash scripts/gitops-tenant.sh remove team-alpha
  kubectl wait --for=delete tenant/team-alpha --timeout=180s || true
  kubectl wait --for=delete namespace/tenant-team-alpha --timeout=240s
  echo "namespace tenant-team-alpha deleted"
  kubectl get tenants
  echo; echo "# operator log for team-alpha (create, idempotent re-reconciles, finalizer)"
  kubectl -n tenant-system logs deploy/tenant-operator --tail=-1 | grep '"tenant":"team-alpha"' |
    python -c "import json,sys
for l in sys.stdin:
    try: d=json.loads(l)
    except ValueError: continue
    print(d.get('ts'), d.get('msg'), {k:v for k,v in d.items() if k in ('kind','name','namespace','operation')})"
} 2>&1 | redact | tee "$P/logs/${PREFIX}reconcile.txt"
sleep 20
bash scripts/playwright.sh "$ROOT/$P/screenshots" "[{\"url\":\"$G\",\"out\":\"${PREFIX}02b-grafana-after-delete.png\",\"wait\":9000}]"
if [ "$PHASE" = phase1-local ]; then   # the coverage matrix names these logs
  cp -f "$P/tests/go-test.txt" "$P/logs/tests-go.txt" 2>/dev/null || true
  cp -f "$P/tests/helm-lint.txt" "$P/logs/helm-lint.txt" 2>/dev/null || true
fi
echo "proof captured in $P"
