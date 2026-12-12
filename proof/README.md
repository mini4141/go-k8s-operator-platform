# Proof index

Everything here is produced by scripts (`scripts/test-all.sh`, `scripts/capture-proof.sh`, `scripts/ansible-run.sh`, `scripts/jenkins-run.sh`, `scripts/verify-destroyed.sh`), never by hand. Account IDs, keys and the deployer IP are redacted.

## Phase 1: local (kind)

| Artifact | What it proves |
|---|---|
| `phase1-local/tests/go-test.txt`, `junit-go.xml` | Go vet, unit tests (spec to object mapping, API, MCP), envtest reconciler test against a real API server |
| `phase1-local/tests/kind-integration.txt` | On kind: Tenant applied, Ready, four objects present, deleted quota recreated (idempotent reconcile), finalizer removes the namespace |
| `phase1-local/tests/mcp-agent.txt` | Scripted agent creates a tenant over MCP and polls it to Ready |
| `phase1-local/tests/helm-lint.txt`, `static-checks.txt` | Helm lint of three charts; shell syntax, Terraform fmt, Kustomize builds |
| `phase1-local/logs/tests-go.txt`, `helm-lint.txt` | Copies of the two reports above, under the names the coverage matrix uses |
| `phase1-local/logs/gitops-sync.txt` | A Tenant committed to the Git repo is synced by ArgoCD (no kubectl apply) and built by the operator |
| `phase1-local/logs/mcp-session.txt` | Full MCP session: initialize, tools/list (three tools), create_tenant, tenant_status until Ready, list_tenants |
| `phase1-local/logs/istio-mtls.txt` | STRICT mTLS: the API's SPIFFE identity arrives at the tenant; a pod without a sidecar is refused; canary split about 80/20 over 50 calls |
| `phase1-local/logs/s3-export.txt` | API writes a tenant snapshot to the S3 stand-in and it reads back |
| `phase1-local/logs/reconcile.txt` | Tenant removed from Git, ArgoCD prunes it, finalizer deletes the namespace; operator log of create, reconcile and cleanup |
| `phase1-local/logs/prometheus-tenants.txt` | `tenants_total` by phase as Prometheus scraped it from the operator |
| `phase1-local/logs/ansible-apply.txt` | Node prerequisite playbook on the kind node, second run `changed=0` |
| `phase1-local/logs/jenkins-run.txt` | Jenkins pipeline console: Go vet and tests, Helm lint, image builds |
| `phase1-local/screenshots/01-argocd.png` | ArgoCD app of apps: five applications Synced and Healthy |
| `phase1-local/screenshots/01b-argocd-tenants.png` | The tenants application tree with the committed Tenant |
| `phase1-local/screenshots/02-grafana.png` | Tenant dashboard: Ready tenants rising after the GitOps and MCP steps, workload traffic, operator logs from Loki |
| `phase1-local/screenshots/02b-grafana-after-delete.png` | The count drops after the Tenant is removed from Git |
| `phase1-local/screenshots/03-ci.png`, `03c-jenkins-console.png` | Jenkins stage view and console, all stages green |
| `phase1-local/screenshots/03b-github-actions.png` | GitHub Actions run on `main`: test and kind jobs green |
| `phase1-local/screenshots/04-prometheus.png` | Prometheus query `tenants_total` |

## Phase 2: cloud (EKS)

Same demo on EKS 1.35 (one `m7i-flex.large` node, ap-southeast-2), from `scripts/capture-proof.sh phase2-cloud` and `scripts/cloud-resources.sh`. Window 17:45Z to 19:07Z on 2026-12-12.

| Artifact | What it proves |
|---|---|
| `phase2-cloud/resources.txt` | Terraform state, EKS cluster and node group, VPC CNI config (prefix delegation, network policy), ECR images, S3 bucket, IRSA trust condition, no NAT gateway |
| `phase2-cloud/logs/cloud-tenants.txt` | Node allocatable (40 pods), Tenants Ready on EKS, ArgoCD applications, pods running images from ECR |
| `phase2-cloud/logs/cloud-gitops-sync.txt` | A Tenant committed to Git is synced by ArgoCD on EKS and built by the operator |
| `phase2-cloud/logs/cloud-mcp-session.txt` | The scripted agent creates `team-beta` over MCP on EKS (answered by the canary API) and reads it to Ready |
| `phase2-cloud/logs/cloud-s3-export.txt` | The API writes to the real S3 bucket with the IRSA web identity (no keys); read back with the CLI |
| `phase2-cloud/logs/cloud-istio-mtls.txt` | STRICT mTLS with the API's SPIFFE identity, plaintext refused, canary 12 of 50 calls |
| `phase2-cloud/logs/cloud-reconcile.txt` | Tenant removed from Git, pruned by ArgoCD, namespace removed by the finalizer; operator log |
| `phase2-cloud/logs/cloud-prometheus-tenants.txt` | `tenants_total` scraped on EKS |
| `phase2-cloud/screenshots/cloud-01-argocd.png` (spec name `01-cloud-argocd.png`) | ArgoCD on EKS: five applications Synced and Healthy |
| `phase2-cloud/screenshots/cloud-01b-argocd-tenants.png` | Tenants application tree on EKS |
| `phase2-cloud/screenshots/cloud-02-grafana.png` (spec name `02-cloud-grafana.png`) | Tenant dashboard on EKS with Loki operator logs |
| `phase2-cloud/screenshots/cloud-02b-grafana-after-delete.png`, `cloud-04-prometheus.png` | Count after the Git removal; Prometheus query |

## Phase 3: destroy

`phase3-destroy/verify-destroyed.txt`: output of `scripts/verify-destroyed.sh` after `scripts/destroy.sh`.
