#!/usr/bin/env bash
# Local platform on kind: registry (stand-in for ECR), S3 stand-in, then bootstrap.sh.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
TAG="${IMAGE_TAG:-$(git rev-parse --short=7 HEAD)}"
mkdir -p .local

log "local registry $REGISTRY_NAME on localhost:$REGISTRY_PORT"
if ! docker inspect "$REGISTRY_NAME" >/dev/null 2>&1; then
  docker run -d --restart=no --name "$REGISTRY_NAME" --label "$LABEL" -p "127.0.0.1:$REGISTRY_PORT:5000" registry:3.1.4 >/dev/null
fi

if ! kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  log "kind cluster $CLUSTER"
  kind create cluster --name "$CLUSTER" --config local/kind.yaml --kubeconfig "$KUBECONFIG" --wait 180s
fi
# Let the node pull localhost:5001/* from the registry container.
docker network connect kind "$REGISTRY_NAME" 2>/dev/null || true
for node in $(kind get nodes --name "$CLUSTER"); do
  docker exec "$node" sh -c "mkdir -p /etc/containerd/certs.d/localhost:$REGISTRY_PORT && printf '[host.\"http://$REGISTRY_NAME:5000\"]\n' > /etc/containerd/certs.d/localhost:$REGISTRY_PORT/hosts.toml"
done

bash scripts/build-images.sh "localhost:$REGISTRY_PORT" "$TAG"
kubectl apply -f local/s3mock.yaml >/dev/null

IMAGE_REGISTRY="localhost:$REGISTRY_PORT" IMAGE_TAG="$TAG" \
  S3_ENDPOINT=http://s3.storage.svc.cluster.local:9090 LOCAL_ACCESS_KEY=local-only \
  bash scripts/bootstrap.sh
bash scripts/seed.sh
log "up. Port-forwards for the UIs: scripts/pf.sh start"
