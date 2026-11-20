# One Identity Center group with its own permission set, assigned to a set of accounts.
# Permissions go to the group, never to a user directly.

locals {
  permission_set_name = coalesce(var.permission_set_name, var.name)
}

resource "aws_ssoadmin_permission_set" "this" {
  name             = local.permission_set_name
  description      = var.description
  instance_arn     = var.instance_arn
  session_duration = var.session_duration
}

resource "aws_ssoadmin_managed_policy_attachment" "this" {
  for_each = toset(var.managed_policy_arns)

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this.arn
  managed_policy_arn = each.key
}

resource "aws_ssoadmin_permission_set_inline_policy" "this" {
  count = var.inline_policy == null ? 0 : 1

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this.arn
  inline_policy      = var.inline_policy
}

resource "aws_identitystore_group" "this" {
  identity_store_id = var.identity_store_id
  display_name      = var.name
  description       = var.group_description
}

data "aws_identitystore_user" "this" {
  for_each = toset(var.members)

  identity_store_id = var.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.key
    }
  }
}

resource "aws_identitystore_group_membership" "this" {
  for_each = data.aws_identitystore_user.this

  identity_store_id = var.identity_store_id
  group_id          = aws_identitystore_group.this.group_id
  member_id         = each.value.user_id
}

resource "aws_ssoadmin_account_assignment" "this" {
  for_each = var.account_ids

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this.arn
  principal_type     = "GROUP"
  principal_id       = aws_identitystore_group.this.group_id
  target_type        = "AWS_ACCOUNT"
  target_id          = each.value

  # Provision the policies into the permission set before assigning it.
  depends_on = [
    aws_ssoadmin_managed_policy_attachment.this,
    aws_ssoadmin_permission_set_inline_policy.this,
  ]
}
