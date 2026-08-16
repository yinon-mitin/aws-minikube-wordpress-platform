#!/usr/bin/env bash
set -Eeuo pipefail

readonly CONFIG_FILE="/etc/aws-minikube-wordpress/environment"

if [[ ! -r "$CONFIG_FILE" ]]; then
  echo "ERROR: missing $CONFIG_FILE" >&2
  exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"

echo "Authenticating Docker to $ECR_REGISTRY"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$ECR_REGISTRY"

echo "Mirroring $WORDPRESS_SOURCE_IMAGE to $WORDPRESS_ECR:$WORDPRESS_IMAGE_TAG"
docker pull "$WORDPRESS_SOURCE_IMAGE"
docker tag "$WORDPRESS_SOURCE_IMAGE" "$WORDPRESS_ECR:$WORDPRESS_IMAGE_TAG"
docker push "$WORDPRESS_ECR:$WORDPRESS_IMAGE_TAG"

echo "Mirroring $MARIADB_SOURCE_IMAGE to $MARIADB_ECR:$MARIADB_IMAGE_TAG"
docker pull "$MARIADB_SOURCE_IMAGE"
docker tag "$MARIADB_SOURCE_IMAGE" "$MARIADB_ECR:$MARIADB_IMAGE_TAG"
docker push "$MARIADB_ECR:$MARIADB_IMAGE_TAG"
