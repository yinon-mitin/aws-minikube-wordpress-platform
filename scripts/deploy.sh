#!/usr/bin/env bash
set -Eeuo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
readonly TERRAFORM_DIR="$PROJECT_ROOT/terraform"
readonly ANSIBLE_DIR="$PROJECT_ROOT/ansible"
readonly INVENTORY_FILE="$ANSIBLE_DIR/inventory.ini"
readonly PLAN_FILE=".terraform/platform.tfplan"

"$SCRIPT_DIR/check-prereqs.sh"

if [[ ! -f "$TERRAFORM_DIR/terraform.tfvars" ]]; then
  echo "ERROR: copy terraform/terraform.tfvars.example to terraform/terraform.tfvars and edit it first." >&2
  exit 1
fi

terraform -chdir="$TERRAFORM_DIR" init
terraform -chdir="$TERRAFORM_DIR" fmt -check -recursive
terraform -chdir="$TERRAFORM_DIR" validate
terraform -chdir="$TERRAFORM_DIR" plan -out="$PLAN_FILE"

if [[ "${AUTO_APPROVE:-0}" != "1" ]]; then
  read -r -p "Apply this reviewed Terraform plan? [y/N] " confirmation
  if [[ "$confirmation" != "y" && "$confirmation" != "Y" ]]; then
    echo "Deployment cancelled before creating resources."
    exit 0
  fi
fi

terraform -chdir="$TERRAFORM_DIR" apply "$PLAN_FILE"

ec2_ip="$(terraform -chdir="$TERRAFORM_DIR" output -raw ec2_public_ip)"
wordpress_ecr="$(terraform -chdir="$TERRAFORM_DIR" output -raw wordpress_ecr_repository_url)"
mariadb_ecr="$(terraform -chdir="$TERRAFORM_DIR" output -raw mariadb_ecr_repository_url)"
ecr_registry="${wordpress_ecr%%/*}"
aws_region="$(terraform -chdir="$TERRAFORM_DIR" output -raw aws_region)"

cat > "$INVENTORY_FILE" <<EOF
[minikube]
$ec2_ip ansible_user=ubuntu ansible_ssh_private_key_file=$SSH_PRIVATE_KEY_PATH ansible_ssh_common_args='-o StrictHostKeyChecking=accept-new'
EOF

chmod 600 "$INVENTORY_FILE"

echo "Waiting for SSH on $ec2_ip..."
for attempt in {1..30}; do
  if ssh \
    -i "$SSH_PRIVATE_KEY_PATH" \
    -o BatchMode=yes \
    -o ConnectTimeout=5 \
    -o StrictHostKeyChecking=accept-new \
    "ubuntu@$ec2_ip" true 2>/dev/null; then
    break
  fi

  if [[ "$attempt" == "30" ]]; then
    echo "ERROR: SSH did not become ready after 5 minutes." >&2
    exit 1
  fi

  sleep 10
done

ANSIBLE_CONFIG="$ANSIBLE_DIR/ansible.cfg" ansible-playbook \
  --inventory "$INVENTORY_FILE" \
  "$ANSIBLE_DIR/playbook.yml" \
  --extra-vars "aws_region=$aws_region" \
  --extra-vars "wordpress_ecr=$wordpress_ecr" \
  --extra-vars "mariadb_ecr=$mariadb_ecr" \
  --extra-vars "ecr_registry=$ecr_registry"

cat <<EOF

Deployment completed.

Add this line to your workstation hosts file:
$ec2_ip wordpress.local

WordPress: http://wordpress.local:8080
Grafana:   http://$ec2_ip:3000

Run ./scripts/verify.sh for end-to-end checks.
EOF
