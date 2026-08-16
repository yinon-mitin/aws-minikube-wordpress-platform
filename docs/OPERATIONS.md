# Operations and Troubleshooting

## Existing IAM instance profiles

By default, Terraform creates a least-privilege IAM role and EC2 instance
profile for ECR access. Organizations with centrally managed IAM may deny
actions such as `iam:TagRole`, `iam:CreateInstanceProfile`, or `iam:PassRole`.
If an administrator provides an existing EC2 instance profile with ECR push and
pull permissions, set its name in `terraform/terraform.tfvars`:

```hcl
existing_instance_profile_name = "existing-ec2-ecr-profile"
```

Terraform then skips creation of the IAM role, inline policy, and instance
profile and attaches the supplied profile to EC2. Confirm the profile's actual
permissions with the account administrator; an existing profile may grant more
access than this project normally requires.

Do not infer permissions from the profile name. Before deploying, verify from
the EC2 host that the profile can obtain an ECR authorization token:

```bash
aws ecr get-login-password --region us-east-1 >/dev/null
```

An `AccessDeniedException` for `ecr:GetAuthorizationToken` means that profile
cannot be used by this deployment, even if its name contains `ecr`.

Terraform's working-directory global option uses one leading hyphen:

```bash
terraform -chdir=terraform plan
```

`terraform --chdir=terraform plan` is invalid.

## Connect to the host

```bash
export SSH_PRIVATE_KEY_PATH=/absolute/path/to/private-key.pem
EC2_IP="$(terraform -chdir=terraform output -raw ec2_public_ip)"
ssh -i "$SSH_PRIVATE_KEY_PATH" "ubuntu@$EC2_IP"
```

## Platform status

```bash
minikube status
kubectl get nodes -o wide
kubectl get all,pvc,ingress -n wordpress
kubectl get pods -n ingress-nginx
kubectl get pods -n monitoring
helm list -A
```

The automated equivalent is:

```bash
./scripts/verify.sh
```

## Logs

WordPress and MariaDB:

```bash
kubectl logs -n wordpress deployment/wordpress --all-pods=true --tail=200
kubectl logs -n wordpress statefulset/wordpress-mariadb --tail=200
```

Ingress:

```bash
kubectl logs -n ingress-nginx deployment/ingress-nginx-controller --tail=200
sudo journalctl -u wordpress-ingress-forward.service -n 100 --no-pager
```

Grafana bridge and ECR refresh:

```bash
sudo journalctl -u grafana-forward.service -n 100 --no-pager
sudo journalctl -u ecr-secret-refresh.service -n 100 --no-pager
systemctl list-timers ecr-secret-refresh.timer
```

## Re-run deployment

`scripts/deploy.sh` is safe to re-run. Terraform converges AWS resources, Ansible is mostly idempotent, and Helm uses `upgrade --install`.

To re-run only the remote Kubernetes deployment:

```bash
sudo -u ubuntu HOME=/home/ubuntu /opt/aws-minikube-wordpress/scripts/deploy-stack.sh
```

This currently mirrors the images again. ECR layer deduplication prevents unchanged layers from being uploaded again, although registry API requests still occur.

## `ErrImagePull` or `ImagePullBackOff`

Check the image reference and Secret:

```bash
kubectl describe pod -n wordpress POD_NAME
kubectl get secret ecr-registry -n wordpress
```

Refresh the ECR token manually:

```bash
sudo systemctl start ecr-secret-refresh.service
sudo journalctl -u ecr-secret-refresh.service -n 50 --no-pager
```

Confirm that the EC2 role is attached and can access ECR:

```bash
aws sts get-caller-identity
source /etc/aws-minikube-wordpress/environment
aws ecr get-login-password --region "$AWS_REGION" >/dev/null
```

## WordPress `CrashLoopBackOff`

Confirm that MariaDB is ready and that the Secret exists:

```bash
kubectl get pod,statefulset,service,secret -n wordpress
kubectl logs -n wordpress statefulset/wordpress-mariadb --tail=200
kubectl describe deployment wordpress -n wordpress
```

The expected database host is `wordpress-mariadb:3306`.

## MariaDB PVC remains `Pending`

```bash
minikube addons enable default-storageclass
minikube addons enable storage-provisioner
kubectl get storageclass
kubectl describe pvc wordpress-db-data -n wordpress
```

The Minikube StorageClass should be marked as default.

## WordPress returns 404 from NGINX

Check the Ingress host and send the required Host header:

```bash
kubectl get ingress -n wordpress
curl -I -H 'Host: wordpress.local' http://127.0.0.1:8080/wp-login.php
```

On the workstation, verify `/etc/hosts` maps `wordpress.local` to the EC2 public IP and use port `8080`.

## Port 8080 or 3000 is unavailable

```bash
sudo systemctl status wordpress-ingress-forward.service
sudo systemctl status grafana-forward.service
sudo ss -lntp | grep -E ':8080|:3000'
```

Restart the bridges:

```bash
sudo systemctl restart wordpress-ingress-forward.service grafana-forward.service
```

Also confirm that your current public IP still matches Terraform's `allowed_cidr`. Residential addresses can change.

## Monitoring Pods are Pending or OOMKilled

The complete stack is memory intensive. Inspect capacity and requests:

```bash
kubectl top nodes
kubectl top pods -A
kubectl describe pod -n monitoring POD_NAME
```

If the host is consistently constrained, change `instance_type` to `t3.xlarge`, run `terraform apply`, and re-run the Ansible deployment. Changing instance type replaces or stops/starts the instance depending on AWS/Terraform behavior; review the plan first.

## Terraform cannot delete ECR

The example enables `ecr_force_delete = true`. If it was disabled, remove the images first or re-enable it and review the plan:

```bash
aws ecr list-images --repository-name REPOSITORY --query 'imageIds[*]' --output json
```

Avoid manually deleting Terraform-managed resources unless recovering from a failed destroy.

## SSH host-key warning after recreation

EC2 public IPs may be reused. Verify that Terraform created a new instance, then remove only the stale entry for that IP:

```bash
ssh-keygen -R "$EC2_IP"
```

Reconnect with `StrictHostKeyChecking=accept-new`. Never disable host-key checking globally.

## Password recovery

Generated values are stored only on EC2:

```bash
cat ~/.config/aws-minikube-wordpress/secrets.env
```

Treat this output as sensitive. Do not paste it into issues, screenshots, or Git commits.

If the file is lost while MariaDB data persists, generating a new password will not update the existing database user automatically. Restore the original value or intentionally reset the database credentials.
