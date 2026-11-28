terraform {
  required_version = "~> 1.11"

  # State lives in management with every other folder; the resources live in this account.
  # The state bucket's policy (bootstrap/) lets this account's own SSO roles reach only this
  # key, so AWS_PROFILE covers both backend and provider: prod-readonly for plan (via
  # .envrc), prod-admin for apply.
  #
  # workspace_key_prefix keeps workspace listing inside this folder's prefix too. Terraform
  # lists "<prefix>/" to find workspaces; with the default "env:" that listing would be
  # denied, which Terraform only tolerates with a warning.
  backend "s3" {
    bucket               = "codazo-foundations-tfstate"
    key                  = "accounts/prod/terraform.tfstate"
    workspace_key_prefix = "accounts/prod/env:"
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

# Credentials come from AWS_PROFILE: prod-readonly for plan, prod-admin for apply.
provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      ManagedBy = "terraform"
      Repo      = "https://github.com/sztamas/codazo-foundations"
      Folder    = "accounts/prod"
    }
  }
}
