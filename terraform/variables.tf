variable "aws_region" {
  description = "AWS region for all regional resources."
  type        = string
  default     = "us-east-1"
}

variable "owner" {
  description = "Owner tag applied to every supported AWS resource."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "project_name" {
  description = "Project name used in AWS names and tags."
  type        = string
  default     = "aws-minikube-wordpress"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{2,30}$", var.project_name))
    error_message = "project_name must be 3-31 lowercase letters, numbers, or hyphens."
  }
}

variable "environment" {
  description = "Environment tag."
  type        = string
  default     = "development"
}

variable "allowed_cidr" {
  description = "Trusted public IPv4 CIDR allowed to reach SSH, WordPress, and Grafana; normally one /32 address."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.allowed_cidr)) && var.allowed_cidr != "0.0.0.0/0"
    error_message = "allowed_cidr must be a valid restricted CIDR and must not be 0.0.0.0/0."
  }
}

variable "key_name" {
  description = "Name of an existing EC2 Key Pair in aws_region."
  type        = string

  validation {
    condition     = length(trimspace(var.key_name)) > 0
    error_message = "key_name must not be empty."
  }
}

variable "existing_instance_profile_name" {
  description = "Optional existing EC2 instance profile. When set, Terraform skips IAM role, policy, and profile creation. The profile must allow ECR push and pull operations."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition     = var.existing_instance_profile_name == null || length(trimspace(var.existing_instance_profile_name)) > 0
    error_message = "existing_instance_profile_name must be null or a non-empty instance profile name."
  }
}

variable "instance_type" {
  description = "EC2 type for Minikube. t3.large is the cost-conscious default; t3.xlarge offers more headroom."
  type        = string
  default     = "t3.large"

  validation {
    condition     = contains(["t3.large", "t3.xlarge"], var.instance_type)
    error_message = "instance_type must be t3.large or t3.xlarge."
  }
}

variable "root_volume_size" {
  description = "Encrypted gp3 root volume size in GiB."
  type        = number
  default     = 40

  validation {
    condition     = var.root_volume_size >= 30 && var.root_volume_size <= 100
    error_message = "root_volume_size must be between 30 and 100 GiB."
  }
}

variable "vpc_cidr" {
  description = "CIDR for the dedicated VPC."
  type        = string
  default     = "10.42.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR."
  }
}

variable "public_subnet_cidr" {
  description = "CIDR for the public Minikube subnet."
  type        = string
  default     = "10.42.1.0/24"

  validation {
    condition     = can(cidrnetmask(var.public_subnet_cidr))
    error_message = "public_subnet_cidr must be a valid IPv4 CIDR."
  }
}

variable "wordpress_repository_name" {
  description = "Amazon ECR repository name for the WordPress image."
  type        = string
  default     = "platform-wordpress"
}

variable "mariadb_repository_name" {
  description = "Amazon ECR repository name for the MariaDB image."
  type        = string
  default     = "platform-mariadb"
}

variable "ecr_force_delete" {
  description = "Allow terraform destroy to remove ECR repositories that still contain mirrored images."
  type        = bool
  default     = true
}
