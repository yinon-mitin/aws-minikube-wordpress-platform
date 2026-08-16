output "aws_account_id" {
  description = "AWS account receiving the resources."
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "AWS region used by the deployment."
  value       = var.aws_region
}

output "ec2_instance_id" {
  description = "Minikube EC2 instance ID."
  value       = aws_instance.minikube.id
}

output "ec2_public_ip" {
  description = "Public IPv4 address of the Minikube host."
  value       = aws_instance.minikube.public_ip
}

output "wordpress_ecr_repository_url" {
  description = "ECR repository URL for WordPress."
  value       = aws_ecr_repository.wordpress.repository_url
}

output "mariadb_ecr_repository_url" {
  description = "ECR repository URL for MariaDB."
  value       = aws_ecr_repository.mariadb.repository_url
}

output "wordpress_url" {
  description = "WordPress URL after adding the documented hosts-file entry."
  value       = "http://wordpress.local:8080"
}

output "grafana_url" {
  description = "Grafana URL restricted by allowed_cidr."
  value       = "http://${aws_instance.minikube.public_ip}:3000"
}

output "ssh_command" {
  description = "SSH command template. Replace the private-key path."
  value       = "ssh -i /path/to/private-key.pem ubuntu@${aws_instance.minikube.public_ip}"
}
