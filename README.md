# Go Kubernetes Operator Platform

[![ci](https://github.com/mini4141/go-k8s-operator-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/mini4141/go-k8s-operator-platform/actions/workflows/ci.yml)

An internal developer platform on Kubernetes. A Go operator watches a `Tenant` resource and gives a team an isolated environment: a namespace in the Istio mesh, a resource quota, a network policy and a monitored sample workload. ArgoCD delivers the operator and the tenants from Git, a REST API and an MCP tool server let people and AI agents create tenants, and Prometheus, Grafana and Loki show what happens. It runs on kind locally and on Amazon EKS, built with Terraform.

**Headline:** a `Tenant` YAML committed to Git becomes a running, monitored environment with no manual step, and removing it from Git cleans everything up through the operator's finalizer.

## Architecture

```mermaid
flowchart LR
  subgraph Git[In-cluster Git server]
    T[gitops/tenants/*.yaml]
    C[charts/ and mesh/]
  end
  AC[ArgoCD app of apps] -->|sync| OP[Tenant operator<br/>controller-runtime]
  Git --> AC
  AG[Agent script] -->|MCP tools over HTTP| MCP[MCP server]
  MCP -->|mTLS, 80/20 canary| API[REST API<br/>stable + canary]
  API -->|create Tenant| K8S[(Kubernetes API)]
  API -->|export| S3[(S3 bucket<br/>IRSA)]
  K8S --> OP
  OP --> NS[tenant namespace:<br/>quota, network policy,<br/>workload, service]
  API -->|mTLS ping| NS
  OP -->|/metrics| PR[Prometheus]
  NS -->|/metrics| PR
  PR --> GF[Grafana]
  LK[Loki + Promtail] --> GF
```

| Part | Where | What it does |
|---|---|---|
| Operator | `operator/` | `Tenant` CRD (`team`, `cpu`, `memory`, `image`), reconcile to namespace, quota, network policy, deployment and service; finalizer; `tenants_total` and `reconcile_errors_total` metrics |
| REST API | `api/` | `GET/POST /tenants`, `GET /tenants/{name}`, `/ping` (calls the tenant through the mesh), `/export` (S3) |
| MCP server | `mcp/` | `list_tenants`, `create_tenant`, `tenant_status` over JSON-RPC on HTTP; `scripts/agent.sh` plays the agent |
| Helm | `charts/` | `tenant-operator` (CRD, RBAC, deployment) and `platform-api` (API stable and canary, MCP server, IRSA service account) |
| GitOps | `gitops/` | ArgoCD app of apps (a Helm chart), tenant manifests path, bootstrap values |
| Mesh | `mesh/` | Kustomize: strict mTLS for the mesh, canary route for the API |
| Observability | `observability/` | Prometheus and Grafana values, tenant dashboard, Loki and Promtail (Kustomize) |
| Infra | `infra/` | Terraform: VPC (public subnets, no NAT), EKS 1.35 with one node, ECR, S3, IRSA role |
| Config | `ansible/` | Node prerequisite playbook (sysctl, registry mirror, runtime check) |
| CI | `.github/workflows/ci.yml`, `ci/Jenkinsfile` | Lint, Go tests with envtest, a tenant lifecycle test on kind; the same checks in Jenkins |

## Quickstart (local, kind)

Needs Docker Desktop, kind, kubectl and Helm. Go runs in containers.

```bash
scripts/dev-up.sh                     # registry, kind, images, Istio, observability, ArgoCD, platform
scripts/test-all.sh                   # every test layer
scripts/pf.sh start                   # ArgoCD :18080, Grafana :13000, Prometheus :19090, MCP :18090
scripts/gitops-tenant.sh add team-alpha
MCP_URL=http://localhost:18090/mcp scripts/agent.sh team-beta search
scripts/capture-proof.sh phase1-local # the whole demo, with screenshots
scripts/dev-down.sh
```

## Deploy and destroy (AWS)

```bash
scripts/deploy.sh                     # terraform apply, images to ECR, same bootstrap on EKS
scripts/capture-proof.sh phase2-cloud
scripts/destroy.sh && scripts/verify-destroyed.sh
```

All AWS calls use the `deployer` profile in `ap-southeast-2`, and every resource is tagged `Project=go-k8s-operator-platform`. EKS runs one `m7i-flex.large` node (the account allows Free Tier eligible types only) with VPC CNI prefix delegation and network policies. The showcase ran 82 minutes and cost about 0.3 USD.

## Proof and write-up

- [proof/README.md](proof/README.md): every artifact and what it proves
- [docs/PORTFOLIO.md](docs/PORTFOLIO.md): problem, architecture, stack table, what was hard, cost
- [docs/DECISIONS.md](docs/DECISIONS.md), [docs/AI_USAGE.md](docs/AI_USAGE.md)
