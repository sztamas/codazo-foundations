terraform {
  required_version = "~> 1.11"

  backend "s3" {
    bucket       = "codazo-foundations-tfstate"
    key          = "billing/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.73"
    }
  }
}

# Credentials come from AWS_PROFILE: mgmt-readonly for plan, mgmt-admin for apply.
# us-east-1: Cost Explorer and anomaly detection live there; budgets are global.
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.management_account_id]

  default_tags {
    tags = {
      ManagedBy = "terraform"
      Repo      = "https://github.com/sztamas/codazo-foundations"
      Folder    = "billing"
    }
  }
}
