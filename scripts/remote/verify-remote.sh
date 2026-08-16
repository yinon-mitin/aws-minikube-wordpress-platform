#!/usr/bin/env bash
set -Eeuo pipefail

echo "== Cluster =="
minikube status
kubectl get nodes -o wide

echo "== WordPress namespace =="
kubectl get deployment,statefulset,pod,service,pvc,ingress --namespace wordpress -o wide
kubectl rollout status deployment/wordpress --namespace wordpress --timeout=2m
kubectl rollout status statefulset/wordpress-mariadb --namespace wordpress --timeout=2m

echo "== Ingress controller =="
kubectl get deployment,pod,service --namespace ingress-nginx

echo "== Monitoring =="
kubectl get deployment,statefulset,pod,service --namespace monitoring

echo "== Helm releases =="
helm list --all-namespaces

echo "== Internal HTTP check =="
kubectl delete pod wordpress-smoke-test --namespace wordpress --ignore-not-found --wait=true >/dev/null
kubectl run wordpress-smoke-test \
  --namespace wordpress \
  --image=curlimages/curl:8.10.1 \
  --restart=Never \
  --rm \
  --attach \
  --quiet \
  --command -- curl -fsS --max-time 20 http://wordpress/wp-login.php >/dev/null

echo "All remote checks passed."
