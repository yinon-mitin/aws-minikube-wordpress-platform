#!/usr/bin/env bash
set -Eeuo pipefail

readonly CONFIG_FILE="/etc/aws-minikube-wordpress/environment"
readonly NAMESPACE="wordpress"
readonly SECRET_NAME="ecr-registry"

if [[ ! -r "$CONFIG_FILE" ]]; then
  echo "ERROR: missing $CONFIG_FILE" >&2
  exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"

kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

ecr_password="$(aws ecr get-login-password --region "$AWS_REGION")"

kubectl create secret docker-registry "$SECRET_NAME" \
  --namespace "$NAMESPACE" \
  --docker-server "$ECR_REGISTRY" \
  --docker-username AWS \
  --docker-password "$ecr_password" \
  --dry-run=client \
  -o yaml \
  | kubectl apply -f -

unset ecr_password
echo "Refreshed $NAMESPACE/$SECRET_NAME"
