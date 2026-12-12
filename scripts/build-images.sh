#!/usr/bin/env bash
# Build the five images and push them to a registry.
#   scripts/build-images.sh <registry> <tag>    e.g. localhost:5001 0.1.0, or the ECR registry
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
REG="${1:?registry}"; TAG="${2:?tag}"
build() { # name pkg [target]
  log "build $1"
  docker build -q --label "$LABEL" --build-arg PKG="$2" --target "${3:-runtime}" -t "$REG/$1:$TAG" . >/dev/null
  docker push -q "$REG/$1:$TAG" >/dev/null
}
build tenant-operator ./operator/cmd/manager
build platform-api ./api/cmd/api
build platform-mcp ./mcp/cmd/mcp
build tenant-app ./tools/tenant-app
build gitserver ./tools/gitserver gitserver
log "images pushed to $REG with tag $TAG"
