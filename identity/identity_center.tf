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
}

# Read-only, everywhere. Unlike Control Tower's AWSReadOnlyAccess (ViewOnlyAccess), the
# AWS-managed ReadOnlyAccess policy can read SCPs, the landing zone and bucket policies,
# so terraform plan works with it.
resource "aws_ssoadmin_permission_set" "read_only" {
  name             = "ReadOnlyAccess"
  description      = "Read everything, change nothing; enough for terraform plan"
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "read_only" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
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
}

resource "aws_ssoadmin_permission_set_inline_policy" "read_only" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  inline_policy      = data.aws_iam_policy_document.read_only_extra.json
}

resource "aws_identitystore_group" "read_only" {
  identity_store_id = local.identity_store_id
  display_name      = "ReadOnly"
  description       = "ReadOnlyAccess in every account"
}

data "aws_identitystore_user" "read_only" {
  for_each = toset(var.read_only_members)

  identity_store_id = local.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.key
    }
  }
}

resource "aws_identitystore_group_membership" "read_only" {
  for_each = data.aws_identitystore_user.read_only

  identity_store_id = local.identity_store_id
  group_id          = aws_identitystore_group.read_only.group_id
  member_id         = each.value.user_id
}

resource "aws_ssoadmin_account_assignment" "read_only" {
  for_each = local.accounts

  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  principal_type     = "GROUP"
  principal_id       = aws_identitystore_group.read_only.group_id
  target_type        = "AWS_ACCOUNT"
  target_id          = each.value

  # Provision the policy into the permission set before assigning it.
  depends_on = [
    aws_ssoadmin_managed_policy_attachment.read_only,
    aws_ssoadmin_permission_set_inline_policy.read_only,
  ]
}
