# AWS Minikube WordPress Platform

[Русская версия](README.ru.md)

An automated platform-engineering project that provisions an isolated AWS environment and deploys a monitored WordPress stack to Minikube.

The project combines Terraform, Ansible, Docker, Amazon ECR, Helm, Kubernetes, NGINX Ingress Controller, Prometheus, and Grafana in one repeatable workflow. It is a single-node reference implementation intended for development and self-hosted environments rather than production traffic.

## What problem this project solves

A manual WordPress-on-Kubernetes setup involves many disconnected steps: creating AWS networking and compute, installing cluster tools, mirroring images, authenticating Kubernetes to ECR, writing manifests, installing ingress and monitoring, exposing services, and cleaning everything up.

This repository turns those steps into a reviewed Terraform plan followed by an idempotent Ansible and Helm deployment:

```bash
./scripts/deploy.sh
```

The result includes:

- a dedicated AWS VPC and public subnet;
- an Ubuntu EC2 Minikube host with encrypted storage and IMDSv2;
- restricted Security Group access from one trusted CIDR;
- EC2 IAM permissions scoped to two Amazon ECR repositories;
- mirrored WordPress and MariaDB images in ECR;
- a two-replica WordPress Deployment;
- a MariaDB StatefulSet, headless Service, and persistent volume;
- an NGINX Ingress Controller;
- Prometheus, Grafana, kube-state-metrics, and a provisioned WordPress dashboard;
- automated ECR pull-secret refresh;
- verification and cleanup scripts.

## Architecture

```mermaid
flowchart TB
    Operator["Operator workstation"]
    Terraform["Terraform"]
    Ansible["Ansible"]

    subgraph AWS["AWS account"]
        VPC["Dedicated VPC"]
        Subnet["Public subnet"]
        SG["Security Group<br/>22, 8080, 3000 from trusted CIDR"]
        EC2["Ubuntu EC2<br/>Minikube + Docker"]
        IAM["IAM instance role"]
        ECRWP["ECR: WordPress"]
        ECRDB["ECR: MariaDB"]

        VPC --> Subnet --> EC2
        SG --> EC2
        IAM --> EC2
        EC2 --> ECRWP
        EC2 --> ECRDB
    end

    subgraph Cluster["Minikube on EC2"]
        Ingress["ingress-nginx"]
        WP["WordPress Deployment x2"]
        Service["WordPress Service"]
        DB["MariaDB StatefulSet"]
        PVC["PersistentVolumeClaim"]
        Monitoring["Prometheus + Grafana"]

        Ingress --> Service --> WP
        WP --> DB
        DB --> PVC
        Monitoring -. scrapes .-> WP
        Monitoring -. observes .-> DB
    end

    Operator --> Terraform --> AWS
    Operator --> Ansible --> EC2
    EC2 --> Cluster
```

Detailed design notes are available in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Tool responsibilities

| Tool | Responsibility |
|---|---|
| Terraform | VPC, subnet, routing, Security Group, EC2, IAM role/profile, ECR repositories |
| Ansible | Docker, AWS CLI, kubectl, Helm, Minikube, host configuration, systemd units |
| Bash | End-to-end orchestration, image mirroring, ECR token refresh, verification, cleanup |
| Helm | WordPress/MariaDB resources, Grafana dashboard, ingress-nginx, kube-prometheus-stack |
| Amazon ECR | Private image registry used by the Kubernetes workloads |
| NGINX Ingress | Host-based HTTP routing to the WordPress Service |
| Prometheus/Grafana | Cluster metrics, availability, running state, CPU, and pod uptime |

## Prerequisites

Install these tools on the workstation:

- Terraform `>= 1.6`;
- AWS CLI v2 with a configured profile, role, or SSO session;
- Ansible Core;
- Git and GNU Make for repository validation;
- Helm 3 for local chart validation;
- SSH client;
- `curl` and `jq`;
- an existing EC2 Key Pair and its private key.

Docker, kubectl, Helm, and Minikube are installed on EC2 automatically. Docker, kubectl, and Minikube are not required on the workstation; the local Helm binary is used only by `make validate`. Local Docker is unnecessary because EC2 mirrors the images into ECR through its instance role.

Verify the AWS identity before continuing:

```bash
aws sts get-caller-identity
```

The active principal needs permission to manage the Terraform resources described in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). By default, the instance receives a project-created role limited to the required ECR operations.

## Cost and safety warning

This project creates billable AWS resources, including an EC2 instance, public IPv4 address, gp3 storage, ECR storage/requests, and data transfer. Prometheus and Grafana make a `t3.large` the practical minimum; `t3.micro` is not suitable for the complete stack.

Before deployment:

- review the Terraform plan;
- restrict `allowed_cidr` to your own public address with `/32`;
- never set it to `0.0.0.0/0`;
- confirm the selected region and instance type;
- run `./scripts/destroy.sh` when finished;
- verify deletion in the AWS Console.

## Quick start

### 1. Configure Terraform

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Edit `terraform/terraform.tfvars`:

```hcl
aws_region   = "us-east-1"
owner        = "your-owner-tag"
project_name = "aws-minikube-wordpress"
environment  = "development"

allowed_cidr = "203.0.113.10/32"
key_name     = "your-existing-key-pair"

instance_type    = "t3.large"
root_volume_size = 40
```

If your AWS organization supplies an existing EC2 instance profile with ECR
push/pull permissions, reuse it instead of creating IAM resources:

```hcl
existing_instance_profile_name = "existing-ec2-ecr-profile"
```

Leave this variable unset to let Terraform create the project's least-privilege
role and instance profile. See
[`docs/OPERATIONS.md`](docs/OPERATIONS.md#existing-iam-instance-profiles) for
permission requirements and troubleshooting details.

Select the AWS profile through the standard credential chain:

```bash
export AWS_PROFILE=default
```

To discover your current public IPv4 address:

```bash
curl -4 https://checkip.amazonaws.com
```

Add `/32` to that address before assigning it to `allowed_cidr`.

### 2. Select the private key

The key must match `key_name` and should use an absolute path:

```bash
export SSH_PRIVATE_KEY_PATH=/absolute/path/to/private-key.pem
chmod 600 "$SSH_PRIVATE_KEY_PATH"
```

### 3. Validate locally

```bash
make validate
```

This checks Terraform formatting/validation, Ansible syntax, Helm rendering, shell syntax, and the dashboard JSON without creating cloud resources.

### 4. Deploy

```bash
./scripts/deploy.sh
```

The script:

1. checks local tools and AWS identity;
2. initializes and validates Terraform;
3. creates a saved Terraform plan;
4. asks for confirmation before applying it;
5. waits for EC2 SSH access;
6. generates a local ignored Ansible inventory;
7. bootstraps Minikube;
8. mirrors images into ECR;
9. installs ingress and monitoring;
10. deploys the application charts;
11. starts restricted port-forward services.

For a non-interactive disposable environment, confirmation can be disabled explicitly:

```bash
AUTO_APPROVE=1 ./scripts/deploy.sh
```

### 5. Configure the local hostname

Read the EC2 public IP:

```bash
terraform -chdir=terraform output -raw ec2_public_ip
```

Add this mapping to the workstation hosts file:

```text
EC2_PUBLIC_IP wordpress.local
```

On macOS/Linux:

```bash
echo "$(terraform -chdir=terraform output -raw ec2_public_ip) wordpress.local" \
  | sudo tee -a /etc/hosts
```

Open:

- WordPress: `http://wordpress.local:8080`
- Grafana: `http://EC2_PUBLIC_IP:3000`

Ports 8080 and 3000 are reachable only from `allowed_cidr`.

### 6. Verify

```bash
./scripts/verify.sh
```

The verification checks:

- Minikube and node status;
- Deployment and StatefulSet rollouts;
- Pods, Services, PVC, and Ingress;
- ingress-nginx and monitoring resources;
- Helm release status;
- WordPress from inside the cluster and through the EC2 bridge;
- Grafana `/api/health`.

## Accessing Grafana

Grafana credentials are generated once on EC2 and stored with mode `0600`:

```text
/home/ubuntu/.config/aws-minikube-wordpress/secrets.env
```

Retrieve the generated admin password over SSH:

```bash
EC2_IP="$(terraform -chdir=terraform output -raw ec2_public_ip)"
ssh -i "$SSH_PRIVATE_KEY_PATH" "ubuntu@$EC2_IP" \
  "grep '^GRAFANA_ADMIN_PASSWORD=' ~/.config/aws-minikube-wordpress/secrets.env"
```

The username is `admin`.

The `WordPress Platform Overview` dashboard is provisioned automatically and includes:

- available WordPress replicas;
- pod uptime in seconds;
- WordPress and MariaDB container running state;
- CPU usage by pod.

The generic dashboards bundled with `kube-prometheus-stack` are disabled. This
keeps the Grafana catalog focused on the project dashboard and avoids shipping
multi-cluster, AIX, macOS, and control-plane dashboards that do not apply to
this single-node Minikube environment. Prometheus metrics and alerting remain
enabled.

## How image delivery works

By default, Terraform creates an EC2 instance profile with push and pull access limited to the two project ECR repositories. An optional existing profile must provide equivalent ECR access and may have a broader permission boundary.

During deployment, the remote automation:

1. pulls `wordpress:latest` and `mariadb:10.6.4-focal` from their public registries;
2. logs Docker into ECR with the EC2 IAM role;
3. tags and pushes both images to the Terraform-created repositories;
4. creates an `ecr-registry` Kubernetes pull secret;
5. deploys workloads that reference the ECR URLs.

ECR authorization tokens expire. A systemd timer refreshes the Kubernetes pull secret every six hours:

```bash
systemctl status ecr-secret-refresh.timer
```

For stronger reproducibility, replace mutable public tags with reviewed image digests or immutable version tags before using this pattern for long-lived environments.

## Kubernetes design

### WordPress

- `Deployment` with two replicas;
- rolling updates with zero intended unavailability;
- preferred pod anti-affinity;
- startup, readiness, and liveness probes;
- resource requests and limits;
- `PodDisruptionBudget` with `minAvailable: 1`;
- `ClusterIP` Service and NGINX Ingress.

### MariaDB

- single-replica `StatefulSet`;
- headless Service for stable DNS;
- `ReadWriteOnce` PVC using the Minikube default StorageClass;
- credentials stored in a Helm-managed Kubernetes Secret;
- startup, readiness, and liveness probes;
- resource requests and limits.

Database and Grafana passwords are generated on EC2. They are never written to Git, Terraform variables, Terraform state, or Ansible inventory.

## Useful operations

Show Terraform outputs:

```bash
terraform -chdir=terraform output
```

Connect to EC2:

```bash
ssh -i "$SSH_PRIVATE_KEY_PATH" \
  "ubuntu@$(terraform -chdir=terraform output -raw ec2_public_ip)"
```

Inspect Kubernetes:

```bash
kubectl get all,pvc,ingress -n wordpress
kubectl get pods -n ingress-nginx
kubectl get pods -n monitoring
helm list -A
```

These Kubernetes commands run on EC2 unless you intentionally copy the Minikube kubeconfig to the workstation.

Redeploy application changes without recreating AWS infrastructure:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook \
  -i ansible/inventory.ini \
  ansible/playbook.yml \
  --extra-vars "aws_region=$(terraform -chdir=terraform output -raw aws_region)" \
  --extra-vars "wordpress_ecr=$(terraform -chdir=terraform output -raw wordpress_ecr_repository_url)" \
  --extra-vars "mariadb_ecr=$(terraform -chdir=terraform output -raw mariadb_ecr_repository_url)" \
  --extra-vars "ecr_registry=$(terraform -chdir=terraform output -raw wordpress_ecr_repository_url | cut -d/ -f1)"
```

See [docs/OPERATIONS.md](docs/OPERATIONS.md) for logs and troubleshooting.

## Cleanup

Destroy the environment as soon as it is no longer needed:

```bash
./scripts/destroy.sh
```

The script first prints a destroy plan and requests confirmation. Terraform then removes:

- EC2 and its root EBS volume;
- Security Group;
- the project-created IAM role, inline policy, and instance profile, when used;
- ECR images and repositories when `ecr_force_delete = true`;
- route table, Internet Gateway, subnet, and VPC.

Afterward, confirm that no EC2 instance or ECR repository remains in the selected region.

## Validation and CI

Local validation:

```bash
make validate
```

Individual checks:

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
ansible-playbook --syntax-check -i ansible/inventory.ini.example ansible/playbook.yml
helm lint helm/wordpress-stack \
  --set wordpress.image.repository=example.invalid/wordpress \
  --set database.image.repository=example.invalid/mariadb \
  --set-string credentials.password=0123456789abcdef \
  --set-string credentials.rootPassword=fedcba9876543210
helm lint helm/observability
jq empty helm/observability/dashboards/wordpress-platform.json
```

GitHub Actions runs equivalent checks without AWS credentials and never provisions resources.

## Repository structure

```text
.
├── .github/workflows/validate.yml
├── terraform/
│   ├── versions.tf
│   ├── variables.tf
│   ├── main.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
├── ansible/
│   ├── ansible.cfg
│   ├── inventory.ini.example
│   ├── playbook.yml
│   └── templates/
├── helm/
│   ├── wordpress-stack/
│   └── observability/
├── monitoring/
│   └── kube-prometheus-stack-values.yaml
├── scripts/
│   ├── deploy.sh
│   ├── verify.sh
│   ├── destroy.sh
│   └── remote/
├── docs/
│   ├── ARCHITECTURE.md
│   ├── OPERATIONS.md
│   └── DEMO.md
├── Makefile
├── README.md
├── README.ru.md
├── SECURITY.md
└── LICENSE
```

## Known limitations

- Minikube is a single-node cluster. Two WordPress replicas demonstrate Deployment behavior but do not survive an EC2 or node failure.
- WordPress uploads and plugins are not stored on shared media. The web tier is therefore appropriate for initial setup and platform demonstrations, not a production multi-writer workload.
- MariaDB has one replica and a node-local dynamically provisioned volume.
- External access uses systemd-managed `kubectl port-forward` bridges. Production platforms should use a managed load balancer and TLS.
- ECR pull authorization relies on a renewable Kubernetes Secret rather than a node credential-provider integration.
- Monitoring retention is intentionally short to fit the single-node host.
- The source image tags are mutable by default.

## License

Released under the MIT License. See [LICENSE](LICENSE).
