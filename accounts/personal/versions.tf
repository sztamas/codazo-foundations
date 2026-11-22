terraform {
  required_version = ">= 1.10"

  # This folder spans two accounts: state lives in management (with every other folder),
  # the resources live in this account. AWS_PROFILE (via .envrc) covers the provider;
  # the backend names its own management profile. Admin, because apply writes state.
  # Revisit when CI arrives: assume_role from management (hub and spoke) removes this.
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
