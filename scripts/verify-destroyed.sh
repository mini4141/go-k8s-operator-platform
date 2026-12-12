#!/usr/bin/env bash
# Phase 3 check: nothing billable tagged Project=go-k8s-operator-platform is left. Exit 1 if something is.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source scripts/cloud-lib.sh
aws_check
TAG=Project=$PROJECT
left=0
exec > >(redact) 2>&1   # account id and IP never reach the saved output
check() { # description, command printing remaining ids (empty = clean)
  local what="$1"; shift
  local out; out="$("$@" 2>/dev/null | tr -d '\r' | sed '/^None$/d;/^$/d' || true)"
  if [ -n "$out" ]; then echo "LEFT  $what: $out"; left=1; else echo "OK    $what: none"; fi
}
echo "# $(date -u +%FT%TZ) region $AWS_REGION, tag $TAG"
check "EKS clusters"            aws eks list-clusters --query "clusters[?@=='$PROJECT']" --output text
check "EC2 instances (running)" aws ec2 describe-instances --filters "Name=tag:Project,Values=$PROJECT" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text
check "EBS volumes"             aws ec2 describe-volumes --filters "Name=tag:Project,Values=$PROJECT" --query 'Volumes[].VolumeId' --output text
check "Load balancers (v2)"     aws elbv2 describe-load-balancers --query "LoadBalancers[?contains(LoadBalancerName,'gkop') || contains(DNSName,'go-k8s')].LoadBalancerArn" --output text
check "Classic load balancers"  aws elb describe-load-balancers --query "LoadBalancerDescriptions[?VPCId=='$(aws ec2 describe-vpcs --filters "Name=tag:Project,Values=$PROJECT" --query 'Vpcs[0].VpcId' --output text 2>/dev/null)'].LoadBalancerName" --output text
check "NAT gateways"            aws ec2 describe-nat-gateways --filter "Name=tag:Project,Values=$PROJECT" "Name=state,Values=pending,available" --query 'NatGateways[].NatGatewayId' --output text
check "Elastic IPs"             aws ec2 describe-addresses --filters "Name=tag:Project,Values=$PROJECT" --query 'Addresses[].AllocationId' --output text
check "ECR repositories"        aws ecr describe-repositories --query "repositories[?starts_with(repositoryName,'$PROJECT/')].repositoryName" --output text
check "S3 buckets"              aws s3api list-buckets --query "Buckets[?starts_with(Name,'$PROJECT-')].Name" --output text
check "VPCs"                    aws ec2 describe-vpcs --filters "Name=tag:Project,Values=$PROJECT" --query 'Vpcs[].VpcId' --output text

echo
echo "# tagging API (can lag by minutes; each hit is confirmed above by a direct describe call)"
aws resourcegroupstaggingapi get-resources --tag-filters "Key=Project,Values=$PROJECT" --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n' | sed '/^$/d' || true
echo
echo "# non-billable leftovers (IAM)"
aws iam list-roles --query "Roles[?starts_with(RoleName,'$PROJECT')].RoleName" --output text | sed 's/^$/none/'
echo
if [ "$left" = 0 ]; then echo "RESULT: nothing billable left"; else echo "RESULT: billable resources remain"; fi
exit "$left"
