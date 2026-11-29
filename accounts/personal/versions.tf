terraform {
  required_version = "~> 1.11"

  # State lives in management with every other folder; the resources live in this account.
  # The state bucket policy (local.member_state in bootstrap/main.tf) lets this account's SSO
  # roles reach only this key; workspace_key_prefix keeps workspace listing inside it too.
  # Details: docs/operations.md, State.
  backend "s3" {
    bucket               = "codazo-foundations-tfstate"
    key                  = "accounts/personal/terraform.tfstate"
    workspace_key_prefix = "accounts/personal/env:"
    region               = "eu-central-1"
    encrypt              = true
    use_lockfile         = true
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

  default_tags {
    tags = {
      ManagedBy = "terraform"
      Repo      = "https://github.com/sztamas/codazo-foundations"
      Folder    = "accounts/personal"
    }
  }
}
