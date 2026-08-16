#!/usr/bin/env bash
set -Eeuo pipefail

readonly PLATFORM_ROOT="/opt/aws-minikube-wordpress"
readonly CONFIG_FILE="/etc/aws-minikube-wordpress/environment"
readonly SECRET_DIR="$HOME/.config/aws-minikube-wordpress"
readonly SECRET_FILE="$SECRET_DIR/secrets.env"

if [[ ! -r "$CONFIG_FILE" ]]; then
  echo "ERROR: missing $CONFIG_FILE" >&2
  exit 1
fi

# shellcheck disable=SC1090
source "$CONFIG_FILE"

mkdir -p "$SECRET_DIR"
chmod 700 "$SECRET_DIR"

if [[ ! -f "$SECRET_FILE" ]]; then
  umask 077
  {
    printf 'DB_PASSWORD=%s\n' "$(openssl rand -hex 24)"
    printf 'DB_ROOT_PASSWORD=%s\n' "$(openssl rand -hex 24)"
    printf 'GRAFANA_ADMIN_PASSWORD=%s\n' "$(openssl rand -hex 24)"
  } > "$SECRET_FILE"
fi

chmod 600 "$SECRET_FILE"

# shellcheck disable=SC1090
source "$SECRET_FILE"

"$PLATFORM_ROOT/scripts/push-images.sh"

helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx --force-update
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update

kubectl create namespace ingress-nginx --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace wordpress --dry-run=client -o yaml | kubectl apply -f -

"$PLATFORM_ROOT/scripts/refresh-ecr-secret.sh"

helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --version "$INGRESS_NGINX_CHART_VERSION" \
  --set controller.service.type=ClusterIP \
  --wait \
  --timeout 10m

helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --version "$KUBE_PROMETHEUS_STACK_CHART_VERSION" \
  --values "$PLATFORM_ROOT/monitoring/kube-prometheus-stack-values.yaml" \
  --set-string "grafana.adminPassword=$GRAFANA_ADMIN_PASSWORD" \
  --wait \
  --timeout 20m

runtime_values="$(mktemp)"
trap 'rm -f "$runtime_values"' EXIT
chmod 600 "$runtime_values"

cat > "$runtime_values" <<EOF
wordpress:
  image:
    repository: "$WORDPRESS_ECR"
    tag: "$WORDPRESS_IMAGE_TAG"
database:
  image:
    repository: "$MARIADB_ECR"
    tag: "$MARIADB_IMAGE_TAG"
credentials:
  database: wordpress
  username: wordpress
  password: "$DB_PASSWORD"
  rootPassword: "$DB_ROOT_PASSWORD"
EOF

helm upgrade --install wordpress "$PLATFORM_ROOT/helm/wordpress-stack" \
  --namespace wordpress \
  --values "$runtime_values" \
  --wait \
  --timeout 15m

helm upgrade --install platform-observability "$PLATFORM_ROOT/helm/observability" \
  --namespace monitoring \
  --wait \
  --timeout 5m

kubectl rollout status deployment/wordpress --namespace wordpress --timeout=10m
kubectl rollout status statefulset/wordpress-mariadb --namespace wordpress --timeout=10m

echo "Kubernetes platform deployment completed successfully."
echo "Grafana credentials are stored on the host in $SECRET_FILE with mode 600."
