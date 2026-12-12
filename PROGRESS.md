# Progress

Cloud window: not started.

## Coverage matrix (SPECS.md section 2)
- [ ] Go for infrastructure software: `operator/`, `api/` -> `logs/tests-go.txt`
- [ ] Kubernetes operators and CRDs: `operator/controllers` -> `logs/reconcile.txt`
- [ ] Helm charts: `charts/` -> `logs/helm-lint.txt`
- [ ] GitOps with ArgoCD: `gitops/` -> `screenshots/01-argocd.png`
- [ ] Service mesh (Istio): `mesh/` -> `logs/istio-mtls.txt`
- [ ] Terraform and AWS (EKS, ECR): `infra/` -> `phase2-cloud/resources.txt`
- [ ] Ansible configuration: `ansible/` -> `logs/ansible-apply.txt`
- [ ] Jenkins pipeline: `ci/Jenkinsfile` -> `screenshots/03-ci.png`
- [ ] Prometheus, Grafana, Loki: `observability/` -> `screenshots/02-grafana.png`
- [ ] AI agent tooling with MCP: `mcp/` -> `logs/mcp-session.txt`
- [ ] CI/CD: `.github/workflows` -> `screenshots/03-ci.png`

## Phase 0: scaffold
- [ ] Layout, README, PROGRESS, DECISIONS, .gitignore, .gitattributes, .env.example, CI workflow

## Phase 1: local (SPECS.md section 9)
- [ ] `tests/`: Go, envtest and kind reports
- [ ] `logs/`: reconcile and finalizer, MCP session, Istio mTLS, Ansible run
- [ ] `screenshots/01-argocd.png`, `02-grafana.png`, `03-ci.png`
- [ ] `scripts/test-all.sh` green, CI green on `main`

## Phase 2: cloud (SPECS.md section 10)
- [ ] `screenshots/01-cloud-argocd.png`, `02-cloud-grafana.png`
- [ ] `logs/cloud-tenants.txt`, `resources.txt`

## Phase 3: destroy (SPECS.md section 11)
- [ ] `destroy.sh` (Tenants, ArgoCD apps, LoadBalancers, ECR, S3, terraform destroy)
- [ ] `verify-destroyed.sh`: no EKS, ECR, load balancers or volumes

## Phase 4: write-up
- [ ] `docs/PORTFOLIO.md`, `README.md`
