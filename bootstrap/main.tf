# Remote state for every codazo-foundations folder, including this one.
# Locking uses S3-native lock files (use_lockfile = true), so no DynamoDB table.

module "tfstate" {
  source = "../modules/private-bucket"

  name              = "codazo-foundations-tfstate"
  lifecycle_rule_id = "expire-old-state-versions"

  additional_policy_documents = [data.aws_iam_policy_document.member_state.json]
}

# Folders whose resources live in a member account. Each account's own SSO roles reach only
# that folder's state key, so one AWS_PROFILE (e.g. sandbox-readonly / sandbox-admin) covers
# both the backend and the provider:
#   ReadOnlyAccess:      read state, take and release the lock (terraform plan)
#   AdministratorAccess: also write state (terraform apply)
# Listing is limited to the folder's prefix. Each accounts/* backend sets
# workspace_key_prefix = "<folder>/env:", so its workspace listing stays inside it too.
# Same-account access (management) comes from IAM policies and needs nothing here.
data "aws_organizations_organization" "this" {}

locals {
  member_state = {
    "accounts/sandbox"  = "codazo-sandbox"
    "accounts/personal" = "tamas-szabo-personal"
  }

  account_ids = { for a in data.aws_organizations_organization.this.accounts : a.name => a.id if a.state == "ACTIVE" }
  bucket_arn  = "arn:aws:s3:::codazo-foundations-tfstate"

  # Identity Center role names carry a random suffix and a region in their path.
  sso_role_arn = {
    for folder, account in local.member_state : folder => {
      read_only = "arn:aws:iam::${local.account_ids[account]}:role/aws-reserved/sso.amazonaws.com/*/AWSReservedSSO_ReadOnlyAccess_*"
      admin     = "arn:aws:iam::${local.account_ids[account]}:role/aws-reserved/sso.amazonaws.com/*/AWSReservedSSO_AdministratorAccess_*"
    }
  }
}

data "aws_iam_policy_document" "member_state" {
  dynamic "statement" {
    for_each = local.member_state

    content {
      sid       = "List${replace(title(replace(statement.key, "/[/-]/", " ")), " ", "")}"
      actions   = ["s3:ListBucket"]
      resources = [local.bucket_arn]

      principals {
        type        = "AWS"
        identifiers = ["arn:aws:iam::${local.account_ids[statement.value]}:root"]
      }

      condition {
        test     = "ArnLike"
        variable = "aws:PrincipalArn"
        values   = values(local.sso_role_arn[statement.key])
      }

      condition {
        test     = "StringLike"
        variable = "s3:prefix"
        values   = ["${statement.key}/*"]
      }
    }
  }

  dynamic "statement" {
    for_each = local.member_state

    content {
      sid     = "ReadAndLock${replace(title(replace(statement.key, "/[/-]/", " ")), " ", "")}"
      actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      resources = [
        "${local.bucket_arn}/${statement.key}/terraform.tfstate.tflock",
      ]

      principals {
        type        = "AWS"
        identifiers = ["arn:aws:iam::${local.account_ids[statement.value]}:root"]
      }

      condition {
        test     = "ArnLike"
        variable = "aws:PrincipalArn"
        values   = values(local.sso_role_arn[statement.key])
      }
    }
  }

  dynamic "statement" {
    for_each = local.member_state

    content {
      sid       = "ReadState${replace(title(replace(statement.key, "/[/-]/", " ")), " ", "")}"
      actions   = ["s3:GetObject"]
      resources = ["${local.bucket_arn}/${statement.key}/terraform.tfstate"]

      principals {
        type        = "AWS"
        identifiers = ["arn:aws:iam::${local.account_ids[statement.value]}:root"]
      }

      condition {
        test     = "ArnLike"
        variable = "aws:PrincipalArn"
        values   = values(local.sso_role_arn[statement.key])
      }
    }
  }

  dynamic "statement" {
    for_each = local.member_state

    content {
      sid       = "WriteState${replace(title(replace(statement.key, "/[/-]/", " ")), " ", "")}"
      actions   = ["s3:PutObject"]
      resources = ["${local.bucket_arn}/${statement.key}/terraform.tfstate"]

      principals {
        type        = "AWS"
        identifiers = ["arn:aws:iam::${local.account_ids[statement.value]}:root"]
      }

      condition {
        test     = "ArnLike"
        variable = "aws:PrincipalArn"
        values   = [local.sso_role_arn[statement.key].admin]
      }
    }
  }
}
