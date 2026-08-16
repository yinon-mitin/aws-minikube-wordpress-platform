#!/usr/bin/env bash
set -Eeuo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
readonly TERRAFORM_DIR="$PROJECT_ROOT/terraform"

if [[ ! -f "$TERRAFORM_DIR/terraform.tfvars" ]]; then
  echo "ERROR: terraform/terraform.tfvars is required to identify the deployment." >&2
  exit 1
fi

terraform -chdir="$TERRAFORM_DIR" plan -destroy

if [[ "${AUTO_APPROVE:-0}" != "1" ]]; then
  read -r -p "Destroy the EC2 host, VPC, IAM resources, and ECR repositories? [y/N] " confirmation
  if [[ "$confirmation" != "y" && "$confirmation" != "Y" ]]; then
    echo "Destroy cancelled."
    exit 0
  fi
fi

terraform -chdir="$TERRAFORM_DIR" destroy -auto-approve
