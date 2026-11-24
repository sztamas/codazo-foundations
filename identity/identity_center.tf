# Our own Identity Center groups, permission sets and assignments. Control Tower's AWS* groups
# and permission sets stay Control Tower's; nothing here touches them.

data "aws_ssoadmin_instances" "this" {}

data "aws_organizations_organization" "this" {}

locals {
  sso_instance_arn  = one(data.aws_ssoadmin_instances.this.arns)
  identity_store_id = one(data.aws_ssoadmin_instances.this.identity_store_ids)

  # Every active account, keyed by name, so new accounts get assignments on the next apply.
  accounts = {
    for a in data.aws_organizations_organization.this.accounts : a.name => a.id
    if a.status == "ACTIVE"
  }

  # Control Tower's accounts; nothing of ours writes there.
  security_accounts = ["log-archive", "audit"]

  # Accounts whose S3 objects the ReadOnly role may not download (metadata stays readable).
  #
  # Only S3 is covered. The managed ReadOnlyAccess policy still reads data in other
  # services: DynamoDB items, CloudWatch Logs events, SSM parameter values, Lambda code.
  # That is fine while personal holds only a bucket. Before adding an account that keeps
  # data anywhere else (codazo-prod, say), widen NoDataReadsInDataAccounts below to those
  # services first, or this list protects less than it seems to.
  data_accounts = ["tamas-szabo-personal"]
}

# Read-only, everywhere: what every *-readonly profile and the agent user use for
# terraform plan. Unlike Control Tower's AWSReadOnlyAccess (ViewOnlyAccess), the
# AWS-managed ReadOnlyAccess policy can read SCPs, the landing zone and bucket policies.
# The inline read_only_extra policy below adjusts it in three ways:
#   - adds Control Tower reads, which the managed policy lacks;
#   - allows writing only the state *.tflock files, so plans can lock;
#   - denies downloading S3 objects in data_accounts (S3 only; see data_accounts).
module "read_only" {
  source = "../modules/sso-group"

  instance_arn      = local.sso_instance_arn
  identity_store_id = local.identity_store_id

  name                = "ReadOnly"
  permission_set_name = "ReadOnlyAccess"
  description         = "Read everything, change nothing; enough for terraform plan"
  group_description   = "ReadOnlyAccess in every account"
  session_duration    = "PT8H"
  managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  inline_policy       = data.aws_iam_policy_document.read_only_extra.json
  members             = lookup(var.group_members, "ReadOnly", [])
  account_ids         = local.accounts
}

# The managed ReadOnlyAccess policy has no Control Tower actions, which landing-zone/ and org/
# need for plan (GetLandingZone, GetEnabledBaseline).
data "aws_iam_policy_document" "read_only_extra" {
  statement {
    sid = "ControlTowerRead"
    actions = [
      "controltower:Describe*",
      "controltower:Get*",
      "controltower:List*",
    ]
    resources = ["*"]
  }

  # Lets terraform plan take and release the S3 lock file. Only *.tflock objects:
  # state files themselves stay read-only.
  statement {
    sid       = "TerraformStateLock"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::codazo-foundations-tfstate/*.tflock"]
  }

  # Personal (and later prod) data stays private even from read-only sessions, AI agents
  # included. They can still list objects and read bucket settings, which is all
  # terraform plan needs, but not download contents. To read the files, use the
  # account's admin profile, deliberately. Keyed on the owning account, not bucket
  # names, so new buckets there are covered automatically.
  statement {
    sid       = "NoDataReadsInDataAccounts"
    effect    = "Deny"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceAccount"
      values   = [for name in local.data_accounts : local.accounts[name]]
    }
  }
}

# Admin when you mean it: short sessions, not in the security accounts.
module "admins" {
  source = "../modules/sso-group"

  instance_arn      = local.sso_instance_arn
  identity_store_id = local.identity_store_id

  name                = "Admins"
  permission_set_name = "AdministratorAccess"
  description         = "Full access; use only to change things"
  group_description   = "AdministratorAccess in every account except log-archive and audit"
  managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
  members             = lookup(var.group_members, "Admins", [])
  account_ids = {
    for name, id in local.accounts : name => id if !contains(local.security_accounts, name)
  }
}

# Invoices, payments and cost data in management; the one to hand an accountant.
module "billing" {
  source = "../modules/sso-group"

  instance_arn      = local.sso_instance_arn
  identity_store_id = local.identity_store_id

  name                = "Billing"
  description         = "Billing and cost management only"
  group_description   = "Billing in the management account"
  managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/Billing"]
  inline_policy       = data.aws_iam_policy_document.billing_extra.json
  members             = lookup(var.group_members, "Billing", [])
  account_ids = {
    for name, id in local.accounts : name => id if id == var.management_account_id
  }
}

# What the Billing dashboard and Console Home call that job-function/Billing lacks
# (found from the role's AccessDenied events on 20 Nov 2026). All read-only.
data "aws_iam_policy_document" "billing_extra" {
  statement {
    sid = "CostRead"
    actions = [
      "ce:Describe*",
      "ce:Get*",
      "ce:List*",
      "cost-optimization-hub:Get*",
      "cost-optimization-hub:List*",
      "freetier:Get*",
      "freetier:List*",
      "support:DescribeTrustedAdvisor*",
    ]
    resources = ["*"]
  }

  statement {
    sid = "ConsoleHome"
    actions = [
      "ec2:DescribeRegions",
      "health:DescribeEventAggregates",
      "notifications:List*",
      "uxc:GetAccountColor",
    ]
    resources = ["*"]
  }
}

moved {
  from = aws_ssoadmin_permission_set.read_only
  to   = module.read_only.aws_ssoadmin_permission_set.this
}

moved {
  from = aws_ssoadmin_managed_policy_attachment.read_only
  to   = module.read_only.aws_ssoadmin_managed_policy_attachment.this["arn:aws:iam::aws:policy/ReadOnlyAccess"]
}

moved {
  from = aws_ssoadmin_permission_set_inline_policy.read_only
  to   = module.read_only.aws_ssoadmin_permission_set_inline_policy.this[0]
}

moved {
  from = aws_identitystore_group.read_only
  to   = module.read_only.aws_identitystore_group.this
}

moved {
  from = aws_identitystore_group_membership.read_only
  to   = module.read_only.aws_identitystore_group_membership.this
}

moved {
  from = aws_ssoadmin_account_assignment.read_only
  to   = module.read_only.aws_ssoadmin_account_assignment.this
}
