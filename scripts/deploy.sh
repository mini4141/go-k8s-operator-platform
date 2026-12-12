#!/usr/bin/env bash
# Phase 2: Terraform (VPC, EKS, ECR, S3, IRSA), images to ECR, then the same bootstrap as kind.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source scripts/cloud-lib.sh
aws_check
TAG="${IMAGE_TAG:-$(git rev-parse --short=7 HEAD)}"
mkdir -p .local
[ -f .local/cloud-start ] || date -u +%FT%TZ > .local/cloud-start
log "cloud window started $(cat .local/cloud-start)"

log "terraform apply"
terraform -chdir=infra init -input=false >/dev/null
terraform -chdir=infra apply -input=false -auto-approve
{
  echo "CLUSTER_NAME=$(terraform -chdir=infra output -raw cluster_name)"
  echo "ECR_REGISTRY=$(terraform -chdir=infra output -raw ecr_registry)"
  echo "ECR_PREFIX=$(terraform -chdir=infra output -raw ecr_prefix)"
  echo "EXPORT_BUCKET=$(terraform -chdir=infra output -raw export_bucket)"
  echo "API_ROLE_ARN=$(terraform -chdir=infra output -raw api_role_arn)"
} > .local/cloud.env
source .local/cloud.env

log "kubeconfig"
aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$AWS_REGION" --profile deployer --kubeconfig "$KUBECONFIG" >/dev/null
kubectl wait node --all --for=condition=Ready --timeout=600s

log "images to ECR"
aws ecr get-login-password --region "$AWS_REGION" --profile deployer | docker login --username AWS --password-stdin "$ECR_REGISTRY" >/dev/null
bash scripts/build-images.sh "$ECR_PREFIX" "$TAG"

IMAGE_REGISTRY="$ECR_PREFIX" IMAGE_TAG="$TAG" EXPORT_BUCKET="$EXPORT_BUCKET" IRSA_ROLE_ARN="$API_ROLE_ARN" \
  S3_ENDPOINT="" LOCAL_ACCESS_KEY="" bash scripts/bootstrap.sh
bash scripts/seed.sh
log "deployed. Capture with: scripts/capture-proof.sh phase2-cloud"
