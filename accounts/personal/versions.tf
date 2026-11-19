terraform {
  required_version = ">= 1.10"

  # State lives in management with the rest; only the provider below points at personal.
  backend "s3" {
    bucket       = "codazo-foundations-tfstate"
    key          = "accounts/personal/terraform.tfstate"
    region       = "eu-central-1"
    profile      = "mgmt-admin"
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

# Credentials come from AWS_PROFILE: personal-readonly for plan, personal-admin for apply.
provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = [var.account_id]
}
