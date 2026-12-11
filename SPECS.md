# SPECS.md: Go Kubernetes Operator Platform

## 1. Summary

An internal developer platform. A `Tenant` custom resource describes a team environment: name, quota, workload image. The Go operator reconciles it into a namespace, a ResourceQuota, a NetworkPolicy and a sample Deployment with a Prometheus scrape config. A REST API and an MCP server offer the same actions to people and agents. ArgoCD keeps the operator and tenants in sync from Git.

**Demo story:**
1. Bootstrap the cluster, ArgoCD and the operator.
2. Commit a `Tenant` manifest and watch ArgoCD sync it.
3. Show the namespace, quota, network policy and workload created.
4. Ask the MCP server to create a second tenant and read its status.
5. Show the Grafana tenant dashboard and Istio mTLS.
6. Delete a tenant and show the finalizer cleaning up.

## 2. Requirement coverage matrix

Each row is a requirement found in the mapped jobs, in generic words (no company names). `Covered by` points to code or config. `Proof` points to a file in `proof/`.

| Requirement | Covered by | Proof |
|---|---|---|
| Go for infrastructure software | `operator/`, `api/` | `logs/tests-go.txt` |
| Kubernetes operators and CRDs | `operator/controllers` | `logs/reconcile.txt` |
| Helm charts | `charts/` | `logs/helm-lint.txt` |
| GitOps with ArgoCD | `gitops/` | `screenshots/01-argocd.png` |
| Service mesh (Istio) | `mesh/` | `logs/istio-mtls.txt` |
| Terraform and AWS (EKS, ECR) | `infra/` | `phase2-cloud/resources.txt` |
| Ansible configuration | `ansible/` | `logs/ansible-apply.txt` |
| Jenkins pipeline | `ci/Jenkinsfile` | `screenshots/03-ci.png` |
| Prometheus, Grafana, Loki | `observability/` | `screenshots/02-grafana.png` |
| AI agent tooling with MCP | `mcp/` | `logs/mcp-session.txt` |
| CI/CD | `.github/workflows` | `screenshots/03-ci.png` |

Mapped jobs (internal, kept out of the repo): 43, 52, 61. Headline items: Go on Kubernetes (operators), Helm, ArgoCD, Terraform, Prometheus/Grafana, Istio, MCP.

## 3. Architecture

```mermaid
flowchart LR
  G[Git gitops path] --> AC[ArgoCD]
  AC --> OP[Tenant operator]
  OP --> NS[Namespace, quota, policy, workload]
  API[REST API] --> OP
  MCP[MCP server] --> API
  AG[Agent script] --> MCP
  OP --> PR[Prometheus]
  PR --> GF[Grafana]
  IS[Istio mTLS] --- NS
```

## 4. Repository layout

```
operator/       controller-runtime operator and CRD
api/            REST API
mcp/            MCP tool server
charts/         Helm for operator and API
gitops/         ArgoCD app of apps, Tenant manifests
mesh/           Istio config
ansible/        node prerequisite playbook
ci/             Jenkinsfile
observability/  dashboards, rules
infra/          Terraform
scripts/  docs/  tests/  proof/
```

## 5. Features (end-to-end)

### F1: Tenant CRD and operator
- `Tenant` spec: `team`, `cpu`, `memory`, `image`.
- Reconcile creates namespace, quota, network policy and a Deployment; a finalizer removes them.
- **Accept:** applying a Tenant yields all four objects and deleting it removes them.

### F2: API
- REST `POST /tenants`, `GET /tenants` that write Tenant resources.
- **Accept:** `POST` through the API produces a Tenant that reconciles.

### F3: GitOps delivery
- ArgoCD app of apps deploys the operator, the API and the Tenant manifests path.
- **Accept:** a commit adds a tenant without a manual apply.

### F4: MCP tools
- The MCP server exposes `list_tenants`, `create_tenant`, `tenant_status` over HTTP; `scripts/agent.sh` calls them.
- **Accept:** the scripted agent creates a tenant and reads its status.

### F5: Observability and mesh
- Operator metrics (`tenants_total`, `reconcile_errors_total`) scraped by Prometheus; Grafana dashboard for tenant count.
- Istio mTLS on the API to tenant calls.
- **Accept:** the dashboard shows the tenant count rise after F3.

## 6. Data model

- `Tenant` CRD: spec `team`, `cpu`, `memory`, `image`; status `phase`, `namespace`

## 7. Interfaces

- **REST:** `POST /tenants`, `GET /tenants`
- **MCP tools:** `list_tenants`, `create_tenant`, `tenant_status`
- **Metrics:** `/metrics` on the operator

## 8. Test plan

| Layer | Test |
|---|---|
| Unit | Go tests for spec to object mapping |
| Envtest | reconciler creates and deletes objects |
| Integration | kind: apply Tenant, wait for Ready |
| MCP | scripted tool calls |
| Chart | `helm lint` |

## 9. Phase 1: Local

kind runs the operator, ArgoCD (from a local Git path), Istio, Prometheus, Grafana and Loki; a Jenkins container runs the pipeline. Local stand-ins: MinIO for S3, local registry for ECR.

- [ ] `tests/`: Go, envtest and kind reports
- [ ] `logs/`: reconcile and finalizer, MCP session, Istio mTLS, Ansible run
- [ ] `screenshots/01-argocd.png`, `02-grafana.png`, `03-ci.png`

## 10. Phase 2: Cloud (AWS)

| Local | AWS |
|---|---|
| kind | EKS |
| local registry | ECR |
| MinIO | S3 |
| local ArgoCD | ArgoCD on EKS |

`scripts/deploy.sh`:
1. `terraform apply` creates VPC, EKS, ECR and IAM roles.
2. Push images, install ArgoCD and sync the app of apps.
3. Apply a Tenant manifest through Git and create a second through MCP.
4. Capture ArgoCD and Grafana output.

- [ ] `screenshots/01-cloud-argocd.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-tenants.txt`, `resources.txt`

## 11. Phase 3: Destroy

`destroy.sh` deletes Tenant resources first, then ArgoCD apps and LoadBalancers, empties ECR and S3, and runs `terraform destroy`. `verify-destroyed.sh` checks for no EKS, ECR, load balancers or volumes.

## 12. Out of scope

No billing, no multi-cluster, no GPU scheduling, no real agent framework.
