terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "codazo-foundations-tfstate"
    key          = "identity/terraform.tfstate"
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

# Credentials come from AWS_PROFILE: mgmt-admin for plan and apply (until a read-only set can plan).
provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = [var.management_account_id]
}
