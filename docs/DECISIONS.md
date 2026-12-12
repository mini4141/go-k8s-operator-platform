# Decisions

One line each: date, decision, reason.

- 2026-12-12: AWS profile is the shared `deployer` (CLAUDE.md said a per-project profile); the operations guide now uses one shared profile for all AWS projects.
- 2026-12-12: Go 1.27 (golang:1.27.5) instead of 1.23; 1.23 is out of support and controller-runtime v0.25 / client-go v0.37 need a newer toolchain.
- 2026-12-12: All Go builds and tests run in containers (golang image, module and build caches in labelled Docker volumes); nothing Go-related is installed or cached on the PC.
- 2026-12-12: Tenant is cluster-scoped (it owns a namespace). Objects carry an owner reference; the finalizer deletes the namespace and releases the Tenant once deletion is accepted (envtest has no namespace controller, so the test checks the deletion request).
- 2026-12-12: MCP server hand-written (JSON-RPC 2.0 over streamable HTTP, JSON responses, protocol 2025-06-18) instead of an SDK: three tools need about 150 lines and no extra dependency.
- 2026-12-12: MinIO swapped for `adobe/s3mock:5.2.3` as the local S3 stand-in: MinIO no longer publishes container images on Docker Hub.
- 2026-12-12: ArgoCD follows an in-cluster Git server (Go `git http-backend` wrapper, `tools/gitserver`) on kind and on EKS. Scripts push a snapshot of the repo to it; the demo commit of a Tenant goes there, so demo commits never touch the GitHub history.
- 2026-12-12: The root ArgoCD application is a Helm chart (`gitops/apps`) so one app of apps serves kind and EKS; the bootstrap script passes the registry, tag, bucket and IRSA role as values.
- 2026-12-12: Istio 1.30.9 from the OCI chart registry (the old HTTP chart repo answers 403). No istioctl: charts install it, kubectl checks it. Kubernetes 1.35 (kind node v1.35.8, EKS 1.35) for Istio 1.30 support.
- 2026-12-12: Observability: prometheus-community/prometheus (server only) and grafana/grafana charts; Loki 3.7 single binary and Promtail 3.6 as plain manifests built with Kustomize.
- 2026-12-12: Ansible targets the kind node through the Docker connection plugin (no SSH, per the guardrails); it is local only.
- 2026-12-12: Helm, kind and the Helm repo cache use `.local/` (HELM_*_HOME) so nothing grows outside the repo.
- 2026-12-12: EKS node `m7i-flex.large` instead of `t3.medium`: the AWS account is on the Free Tier plan, which refuses instance types that are not Free Tier eligible (the node group could not launch t3.medium). m7i-flex.large is the smallest eligible x86 type with enough memory for ArgoCD, Istio and the observability stack. Prefix delegation and maxPods 40 stay.
