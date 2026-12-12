# Progress

Cloud window: started 2026-12-12T17:45:21Z (first resource created by `scripts/deploy.sh`), hard limit 2 hours. Destroy finished 2026-12-12T19:07:21Z (82 minutes); `verify-destroyed.sh` exit 0.

## Disk baseline (2026-12-12, before Phase 0)

- Free on C: 42 GB. Docker WSL disk `docker_data.vhdx` 7.96 GB.
- `docker system df`: images 3 (2.842 GB), containers 3 (running), local volumes 10 (489 MB), build cache 0.
- Containers: roblox-trend-analytics-postgres-1, casebook-embeddings, casebook-vector-db. Networks: bridge, host, none, kind, casebook_default, roblox-trend-analytics_default. No kind clusters.
- Caches: go-build 392 MB, Go module cache 3.9 GB, `.terraform.d` 2.6 GB, npm cache 2.0 GB. This project keeps its own caches in labelled Docker volumes and `.local/`.
- Terraform plugin cache before this project: aws 5.100.0 and 6.74.0, random 3.9.1, no tls. This project added aws 6.75.0 and tls 4.4.2 (removed at cleanup).

## Coverage matrix (SPECS.md section 2)
- [x] Go for infrastructure software: `operator/`, `api/` -> `logs/tests-go.txt`
- [x] Kubernetes operators and CRDs: `operator/controllers` -> `logs/reconcile.txt`
- [x] Helm charts: `charts/` -> `logs/helm-lint.txt`
- [x] GitOps with ArgoCD: `gitops/` -> `screenshots/01-argocd.png`
- [x] Service mesh (Istio): `mesh/` -> `logs/istio-mtls.txt`
- [x] Terraform and AWS (EKS, ECR): `infra/` -> `phase2-cloud/resources.txt`
- [x] Ansible configuration: `ansible/` -> `logs/ansible-apply.txt`
- [x] Jenkins pipeline: `ci/Jenkinsfile` -> `screenshots/03-ci.png`
- [x] Prometheus, Grafana, Loki: `observability/` -> `screenshots/02-grafana.png`
- [x] AI agent tooling with MCP: `mcp/` -> `logs/mcp-session.txt`
- [x] CI/CD: `.github/workflows` -> `screenshots/03-ci.png`

## Phase 0: scaffold
- [x] Layout, README, PROGRESS, DECISIONS, .gitignore, .gitattributes, .env.example, CI workflow

## Phase 1: local (SPECS.md section 9)
Done 2026-12-12 at d7f4544: test-all green (Go, envtest, Helm, kind lifecycle, MCP agent), CI green (test and kind jobs), Jenkins green, Ansible idempotent, demo captured by `scripts/capture-proof.sh phase1-local`.
- [x] `tests/`: Go, envtest and kind reports
- [x] `logs/`: reconcile and finalizer, MCP session, Istio mTLS, Ansible run
- [x] `screenshots/01-argocd.png`, `02-grafana.png`, `03-ci.png`
- [x] `scripts/test-all.sh` green, CI green on `main`

## Phase 2: cloud (SPECS.md section 10)
First node group attempt failed: the account is on the Free Tier plan and refuses `t3.medium`; switched to `m7i-flex.large` (docs/DECISIONS.md). Cloud proof complete, including S3 through IRSA. Screenshots are named `cloud-01-argocd.png` and `cloud-02-grafana.png`.
- [x] `screenshots/01-cloud-argocd.png`, `02-cloud-grafana.png`
- [x] `logs/cloud-tenants.txt`, `resources.txt`

## Phase 3: destroy (SPECS.md section 11)
30 resources destroyed; verify found nothing billable (`proof/phase3-destroy/verify-destroyed.txt`).
- [x] `destroy.sh` (Tenants, ArgoCD apps, LoadBalancers, ECR, S3, terraform destroy)
- [x] `verify-destroyed.sh`: no EKS, ECR, load balancers or volumes

## Phase 4: write-up
- [x] `docs/PORTFOLIO.md`, `README.md`
