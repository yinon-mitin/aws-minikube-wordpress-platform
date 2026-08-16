#!/usr/bin/env bash
set -Eeuo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
readonly TERRAFORM_DIR="$PROJECT_ROOT/terraform"

if [[ -z "${SSH_PRIVATE_KEY_PATH:-}" || ! -f "$SSH_PRIVATE_KEY_PATH" ]]; then
  echo "ERROR: export SSH_PRIVATE_KEY_PATH=/absolute/path/to/key.pem" >&2
  exit 1
fi

ec2_ip="$(terraform -chdir="$TERRAFORM_DIR" output -raw ec2_public_ip)"

ssh \
  -i "$SSH_PRIVATE_KEY_PATH" \
  -o BatchMode=yes \
  -o StrictHostKeyChecking=accept-new \
  "ubuntu@$ec2_ip" \
  /opt/aws-minikube-wordpress/scripts/verify-remote.sh

echo "== External access =="
curl -fsS --max-time 20 --header "Host: wordpress.local" "http://$ec2_ip:8080/wp-login.php" >/dev/null
curl -fsS --max-time 20 "http://$ec2_ip:3000/api/health" | jq .

echo "All local and remote checks passed."
