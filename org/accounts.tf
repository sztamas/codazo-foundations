# role_name, iam_user_access_to_billing and close_on_deletion are left unset on
# imported accounts: they only apply at creation and setting them now would
# force replacement.

resource "aws_organizations_account" "management" {
  name      = "codazo-management"
  email     = var.account_emails["management"]
  parent_id = local.root_id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_account" "log_archive" {
  name      = "log-archive"
  email     = var.account_emails["log_archive"]
  parent_id = aws_organizations_organizational_unit.security.id

  tags = {
    "aws-controltower:remove-default-vpc" = "" # set by Control Tower
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_account" "audit" {
  name      = "audit"
  email     = var.account_emails["audit"]
  parent_id = aws_organizations_organizational_unit.security.id

  tags = {
    "aws-controltower:remove-default-vpc" = "" # set by Control Tower
  }

  lifecycle {
    prevent_destroy = true
  }
}
