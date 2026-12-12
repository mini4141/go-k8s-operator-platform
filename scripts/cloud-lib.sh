#!/usr/bin/env bash
# Cloud settings for deploy, capture, destroy and verify. Source after lib.sh.
export AWS_PROFILE=deployer AWS_REGION=ap-southeast-2 AWS_PAGER=""
export KUBECONFIG_OVERRIDE="$(winpath "$ROOT/.local/kubeconfig-eks")"
export KUBECONFIG="$KUBECONFIG_OVERRIDE"
[ -f "$ROOT/.local/cloud.env" ] && source "$ROOT/.local/cloud.env"
aws_check() {
  aws sts get-caller-identity --profile deployer --query Arn --output text >/dev/null 2>&1 || {
    echo "aws sts get-caller-identity --profile deployer failed: profile missing or expired" >&2; return 1; }
}
ACCOUNT_ID="$(aws sts get-caller-identity --profile deployer --query Account --output text 2>/dev/null | tr -d '\r' || true)"
MY_IP="$(curl -s -m 5 https://checkip.amazonaws.com 2>/dev/null | tr -d '\r\n' || true)"
export ACCOUNT_ID MY_IP
# Redact the account id, the deployer's public IP, tokens and keys before anything is saved.
redact() {
  sed -E -e "s/${ACCOUNT_ID:-NOACCOUNT}/<account-id>/g" -e "s/${MY_IP:-0.0.0.0.0}/<deployer-ip>/g" \
    -e 's/(AKIA|ASIA)[A-Z0-9]{16}/<access-key>/g' -e 's/(eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)/<token>/g'
}
