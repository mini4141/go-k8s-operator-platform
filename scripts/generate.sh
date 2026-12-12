#!/usr/bin/env bash
# Regenerate deepcopy code, the CRD and the operator RBAC from the kubebuilder markers.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
CG=sigs.k8s.io/controller-tools/cmd/controller-gen@v0.23.0
gorun sh -c "go run $CG object paths=./operator/api/... && \
  go run $CG crd paths=./operator/api/... output:crd:dir=charts/tenant-operator/crds && \
  go run $CG rbac:roleName=tenant-operator paths=./operator/controllers/... output:rbac:dir=.local/rbac && \
  gofmt -l . | grep -v '^.local' || true"
log "generated: deepcopy, CRD (charts/tenant-operator/crds), RBAC rules (.local/rbac, copied into the chart role)"
