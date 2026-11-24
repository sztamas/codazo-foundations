terraform {
  required_version = "~> 1.11"

  # State lives in management with every other folder; the resources live in this account.
  # The state bucket's policy (bootstrap/) lets this account's own SSO roles reach only this
  # key, so AWS_PROFILE covers both backend and provider: sandbox-readonly for plan (via
  # .envrc), sandbox-admin for apply.
  backend "s3" {
    bucket       = "codazo-foundations-tfstate"
    key          = "accounts/sandbox/terraform.tfstate"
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

# Credentials come from AWS_PROFILE: sandbox-readonly for plan, sandbox-admin for apply.
provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = [var.account_id]
}
