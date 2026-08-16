# Architecture

## Design goals

The platform is optimized for four goals:

1. one reviewed command path from an empty AWS environment to a working application;
2. explicit ownership boundaries between Terraform, Ansible, Bash, Helm, and Kubernetes;
3. no committed credentials or runtime passwords;
4. complete cleanup through Terraform.

It is intentionally a single-node reference platform, not a production WordPress architecture.

## Provisioning sequence

```text
Workstation
  |
  | terraform plan/apply
  v
AWS: VPC + subnet + EC2 + SG + IAM + ECR
  |
  | SSH / Ansible
  v
EC2: Docker + kubectl + Helm + Minikube
  |
  | remote Bash + Helm
  v
Kubernetes: ingress + application + monitoring
```

Terraform never manages Kubernetes resources, and Helm never manages AWS infrastructure. This separation makes failure recovery and cleanup easier to reason about.

## AWS layer

### Networking

Terraform creates a dedicated `10.42.0.0/16` VPC and one `10.42.1.0/24` public subnet. The subnet has a route to an Internet Gateway because the host needs outbound access to Ubuntu repositories, public container registries, Helm repositories, and AWS APIs.

No NAT Gateway or Load Balancer is created. This keeps the topology and cost small.

### Security Group

Inbound access is restricted to `allowed_cidr`:

| Port | Purpose |
|---:|---|
| 22 | SSH and Ansible |
| 8080 | systemd-managed bridge to ingress-nginx |
| 3000 | systemd-managed bridge to Grafana |

Terraform validation rejects `0.0.0.0/0`.

### Compute

The EC2 host uses the latest official Canonical Ubuntu 24.04 x86_64 gp3 AMI discovered through an AWS data source. It has:

- a public IPv4 address;
- an encrypted, delete-on-termination gp3 volume;
- IMDSv2 with required session tokens;
- an instance profile for ECR access;
- mandatory owner/project/environment tags.

The default `t3.large` provides two vCPUs and 8 GiB memory. Minikube receives two CPUs and 6.5 GiB, leaving capacity for the host operating system.

### ECR and IAM

Two repositories separate the WordPress and MariaDB images. Scan-on-push and AES256 encryption are enabled. Lifecycle policies retain at most ten images.

By default, the project-created EC2 role can obtain an ECR authorization token and push/pull layers only in these two repository ARNs. It receives no general EC2, IAM, VPC, or S3 permissions. An optional administrator-supplied instance profile can be used when IAM creation is centrally restricted; its permission boundary is managed outside this project.

## Host bootstrap layer

Ansible installs pinned versions of kubectl, Minikube, and Helm plus Docker and AWS CLI v2. It starts Minikube with the Docker driver and enables:

- `default-storageclass`;
- `storage-provisioner`;
- `metrics-server`.

Ansible also installs systemd units for:

- WordPress ingress port forwarding;
- Grafana port forwarding;
- periodic ECR secret refresh.

Non-secret deployment configuration is stored under `/etc/aws-minikube-wordpress`. Generated passwords are stored separately in the Ubuntu user's home directory with mode `0600`.

## Image supply chain

The host pulls the configured public WordPress and MariaDB images, authenticates to ECR through its instance role, and pushes the images to the Terraform-created repositories.

Kubernetes uses a namespaced `docker-registry` Secret because Minikube's Docker node does not automatically inherit the host's ECR credentials. An ECR token normally expires after several hours, so a systemd timer recreates the Secret every six hours.

This is a pragmatic single-node solution. A long-lived production cluster should use a supported ECR credential-provider integration and reviewed immutable image digests.

## Kubernetes layer

### WordPress web tier

The `wordpress-stack` Helm chart creates:

- one ServiceAccount without automatic API token mounting;
- one Secret for database credentials;
- a two-replica Deployment;
- a ClusterIP Service;
- an NGINX Ingress;
- a PodDisruptionBudget.

The Deployment has rolling-update settings, preferred pod anti-affinity, probes, and resource controls. Anti-affinity is preferred rather than required because Minikube has only one node.

### Database tier

MariaDB runs in a one-replica StatefulSet with a stable headless-Service name. Its data directory is mounted from a 5 GiB ReadWriteOnce PVC provisioned by Minikube's default StorageClass.

The PVC has the Helm resource-policy `keep`, preventing an accidental Helm uninstall from deleting data immediately. Destroying the EC2 host still removes the underlying Minikube data with the root volume.

### Ingress exposure

The NGINX Ingress Controller runs inside Minikube as a ClusterIP Service. A systemd service runs:

```text
kubectl port-forward --address=0.0.0.0 ... 8080:80
```

This creates an EC2-to-Minikube bridge while the Security Group limits clients to `allowed_cidr`. The Ingress uses `wordpress.local` as its host rule.

### Monitoring

`kube-prometheus-stack` installs Prometheus, Grafana, Alertmanager, node-exporter, and kube-state-metrics. Retention and resource requests are reduced for the single node.

The separate `platform-observability` chart stores the dashboard JSON in a labeled ConfigMap. Grafana's dashboard sidecar discovers and loads it automatically.

The stack's generic bundled dashboards are disabled intentionally. They target
many platforms and topologies that are absent here, while the project dashboard
contains the application and namespace signals required for this deployment.

## Secret flow

```text
openssl rand on EC2
       |
       +--> local mode-0600 secrets.env
       |
       +--> temporary mode-0600 Helm values file
                    |
                    +--> Kubernetes Secret
                    +--> Grafana admin password
```

The temporary values file is deleted by a shell trap. Like any Helm-supplied Secret, the rendered values are still present in Helm release storage inside the cluster. They are not written to Terraform state or Git.

## Failure domains

The entire Kubernetes platform depends on one EC2 instance and one Minikube node. Kubernetes can restart Pods and roll Deployments, but it cannot survive loss of the host. The two WordPress replicas demonstrate application orchestration rather than infrastructure high availability.
