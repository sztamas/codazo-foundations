# Remote state for every codazo-foundations folder, including this one.
# Locking uses S3-native lock files (use_lockfile = true).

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
  # sid names the folder in the statement Sids (letters and digits only).
  member_state = {
    "accounts/personal" = { account = "tamas-szabo-personal", sid = "AccountsPersonal" }
    "accounts/prod"     = { account = "codazo-prod", sid = "AccountsProd" }
    "accounts/sandbox"  = { account = "codazo-sandbox", sid = "AccountsSandbox" }
    "accounts/uat"      = { account = "codazo-uat", sid = "AccountsUat" }
  }

  account_ids = { for a in data.aws_organizations_organization.this.accounts : a.name => a.id if a.state == "ACTIVE" }
  bucket_arn  = "arn:aws:s3:::codazo-foundations-tfstate"

  # Per folder: its account, state key, and the Identity Center roles that may reach it.
  # Role names carry a random suffix and a region in their path, hence the wildcards.
  state_access = {
    for folder, m in local.member_state : folder => {
      sid        = m.sid
      account_id = local.account_ids[m.account]
      prefix     = "${folder}/*"
      state      = "${local.bucket_arn}/${folder}/terraform.tfstate"
      read_only  = "arn:aws:iam::${local.account_ids[m.account]}:role/aws-reserved/sso.amazonaws.com/*/AWSReservedSSO_ReadOnlyAccess_*"
      admin      = "arn:aws:iam::${local.account_ids[m.account]}:role/aws-reserved/sso.amazonaws.com/*/AWSReservedSSO_AdministratorAccess_*"
    }
  }

  # The four statements each folder gets; the policy document below writes them out.
  member_state_statements = concat(
    [for s in local.state_access : {
      sid        = "List${s.sid}"
      actions    = ["s3:ListBucket"]
      resources  = [local.bucket_arn]
      account_id = s.account_id
      roles      = [s.read_only, s.admin]
      prefix     = s.prefix
    }],
    [for s in local.state_access : {
      sid        = "ReadAndLock${s.sid}"
      actions    = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      resources  = ["${s.state}.tflock"]
      account_id = s.account_id
      roles      = [s.read_only, s.admin]
      prefix     = null
    }],
    [for s in local.state_access : {
      sid        = "ReadState${s.sid}"
      actions    = ["s3:GetObject"]
      resources  = [s.state]
      account_id = s.account_id
      roles      = [s.read_only, s.admin]
      prefix     = null
    }],
    [for s in local.state_access : {
      sid        = "WriteState${s.sid}"
      actions    = ["s3:PutObject"]
      resources  = [s.state]
      account_id = s.account_id
      roles      = [s.admin]
      prefix     = null
    }],
  )
}

data "aws_iam_policy_document" "member_state" {
  dynamic "statement" {
    for_each = local.member_state_statements

    content {
      sid       = statement.value.sid
      actions   = statement.value.actions
      resources = statement.value.resources

      principals {
        type        = "AWS"
        identifiers = ["arn:aws:iam::${statement.value.account_id}:root"]
      }

      condition {
        test     = "ArnLike"
        variable = "aws:PrincipalArn"
        values   = statement.value.roles
      }

      # Only the List statements limit which prefix can be listed.
      dynamic "condition" {
        for_each = statement.value.prefix == null ? [] : [statement.value.prefix]

        content {
          test     = "StringLike"
          variable = "s3:prefix"
          values   = [condition.value]
        }
      }
    }
  }
}
