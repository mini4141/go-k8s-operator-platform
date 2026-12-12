#!/usr/bin/env bash
# Phase 2: list the deployed cloud resources (Terraform state and describe calls) and the tenants on EKS.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source scripts/cloud-lib.sh
P=proof/phase2-cloud
mkdir -p "$P/logs"
{
  echo "# $(date -u +%FT%TZ) resources created by Terraform (infra/), region $AWS_REGION"
  terraform -chdir=infra state list
  echo; echo "# EKS cluster"
  aws eks describe-cluster --name "$CLUSTER_NAME" --query 'cluster.{name:name,version:version,status:status,authMode:accessConfig.authenticationMode,oidc:identity.oidc.issuer}' --output table
  echo; echo "# node group"
  aws eks describe-nodegroup --cluster-name "$CLUSTER_NAME" --nodegroup-name default --query 'nodegroup.{status:status,instanceTypes:instanceTypes,ami:amiType,size:scalingConfig.desiredSize}' --output table
  echo; echo "# add-ons"
  for a in vpc-cni coredns kube-proxy; do aws eks describe-addon --cluster-name "$CLUSTER_NAME" --addon-name "$a" --query 'addon.[addonName,addonVersion,status,configurationValues]' --output text; done
  echo; echo "# ECR repositories and pushed images"
  aws ecr describe-repositories --query "repositories[?starts_with(repositoryName,'$PROJECT/')].repositoryUri" --output text | tr '\t' '\n'
  for r in tenant-operator platform-api platform-mcp tenant-app gitserver; do
    aws ecr describe-images --repository-name "$PROJECT/$r" --query 'imageDetails[].[repositoryName,imageTags[0],imageSizeInBytes]' --output text
  done
  echo; echo "# S3 export bucket and IRSA role"
  aws s3api get-bucket-location --bucket "$EXPORT_BUCKET" --output text | sed "s/^/$EXPORT_BUCKET in /"
  aws iam get-role --role-name "$PROJECT-api" --query 'Role.AssumeRolePolicyDocument.Statement[0].Condition' --output json
  echo; echo "# no NAT gateway, public subnets"
  aws ec2 describe-subnets --filters "Name=tag:Project,Values=$PROJECT" --query 'Subnets[].[SubnetId,AvailabilityZone,CidrBlock,MapPublicIpOnLaunch]' --output text
  aws ec2 describe-nat-gateways --filter "Name=tag:Project,Values=$PROJECT" --query 'length(NatGateways)' --output text | sed 's/^/NAT gateways: /'
} 2>&1 | redact > "$P/resources.txt"
{
  echo "# $(date -u +%FT%TZ) EKS: node, tenants, platform pods"
  kubectl get nodes -o wide
  kubectl get node -o jsonpath='{range .items[*]}{.metadata.name}: allocatable pods={.status.allocatable.pods} cpu={.status.allocatable.cpu} memory={.status.allocatable.memory}{"\n"}{end}'
  echo; kubectl get tenants
  echo; kubectl get namespaces -l app.kubernetes.io/managed-by=tenant-operator --show-labels
  echo; kubectl -n argocd get applications
  echo; kubectl get pods -A -o wide | grep -vE '^kube-system'
  echo; echo "# images come from ECR"
  kubectl get pods -A -o jsonpath='{range .items[*]}{.spec.containers[0].image}{"\n"}{end}' | grep ecr | sort -u
} 2>&1 | redact > "$P/logs/cloud-tenants.txt"
log "resources and tenants written to $P"
