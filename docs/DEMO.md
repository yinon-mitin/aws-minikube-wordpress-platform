# 15-Minute Demo Walkthrough

This sequence presents the project as an integrated platform workflow rather than a collection of manifests.

## 0:00-2:00 — Problem and architecture

- Explain the manual steps normally required for AWS, Minikube, ECR, Kubernetes, ingress, and monitoring.
- Show the architecture diagram in `README.md`.
- State the ownership boundary: Terraform for AWS, Ansible for the host, Helm for Kubernetes.

## 2:00-5:00 — Infrastructure as Code

- Open `terraform/main.tf`.
- Highlight the dedicated VPC, trusted CIDR, Ubuntu AMI data source, encrypted gp3 root volume, IMDSv2, ECR scanning, and scoped instance role.
- Run or show:

  ```bash
  terraform -chdir=terraform output
  ```

## 5:00-7:00 — Automated bootstrap and image flow

- Open `ansible/playbook.yml` and `scripts/remote/push-images.sh`.
- Explain why images are mirrored to ECR.
- Explain the ECR Secret expiry and systemd refresh timer.
- Show:

  ```bash
  aws ecr describe-repositories
  systemctl status ecr-secret-refresh.timer
  ```

## 7:00-10:00 — Kubernetes and Helm

- Open `helm/wordpress-stack`.
- Explain Deployment versus StatefulSet, Service versus headless Service, and the PVC.
- Highlight two WordPress replicas, probes, resources, PDB, and Ingress.
- Show:

  ```bash
  kubectl get deployment,statefulset,pod,service,pvc,ingress -n wordpress
  helm list -A
  ```

## 10:00-12:00 — Application

- Open `http://wordpress.local:8080`.
- Show the WordPress initial setup or working site.
- Briefly restart one WordPress Pod and show the Deployment restores two replicas:

  ```bash
  kubectl get pods -n wordpress -l app.kubernetes.io/component=frontend
  kubectl delete pod -n wordpress WORDPRESS_POD_NAME --wait=false
  kubectl get pods -n wordpress -w
  ```

Stop watching after the replacement Pod becomes ready.

## 12:00-14:00 — Observability

- Open Grafana at port 3000.
- Open `WordPress Platform Overview`.
- Explain available replicas, pod uptime, running state, and CPU panels.
- Relate the dashboard to metrics from kube-state-metrics and cAdvisor.

## 14:00-15:00 — Safety, limitations, and cleanup

- Explain trusted-CIDR access, generated passwords, no credentials in Git, and the single-node limitation.
- Show the destroy workflow:

  ```bash
  ./scripts/destroy.sh
  ```

- Emphasize that cleanup is part of the platform lifecycle.
