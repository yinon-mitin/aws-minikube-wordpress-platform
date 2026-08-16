terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Owner       = var.owner
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

# Some centrally managed AWS accounts allow creating an EC2 role and instance
# profile but deny separate IAM tagging actions such as iam:TagRole. Keep the
# regular provider's mandatory tags for infrastructure and use this untagged
# provider only for IAM resources.
provider "aws" {
  alias  = "iam_untagged"
  region = var.aws_region
}
