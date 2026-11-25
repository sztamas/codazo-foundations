# Imported accounts leave role_name and iam_user_access_to_billing unset: they only
# apply at creation, and setting them now would force replacement. close_on_deletion
# only matters on destroy, which prevent_destroy blocks anyway.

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

# Accounts created by Terraform. role_name matches what Control Tower's Account
# Factory uses, so the role Control Tower baselines with exists from day one.
# The API never returns role_name, so it is ignored after creation.

resource "aws_organizations_account" "prod" {
  name      = "codazo-prod"
  email     = var.account_emails["prod"]
  parent_id = aws_organizations_organizational_unit.workloads.id
  role_name = "AWSControlTowerExecution"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }
}

resource "aws_organizations_account" "uat" {
  name      = "codazo-uat"
  email     = var.account_emails["uat"]
  parent_id = aws_organizations_organizational_unit.workloads.id
  role_name = "AWSControlTowerExecution"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }
}

resource "aws_organizations_account" "sandbox" {
  name      = "codazo-sandbox"
  email     = var.account_emails["sandbox"]
  parent_id = aws_organizations_organizational_unit.sandbox.id
  role_name = "AWSControlTowerExecution"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }
}

resource "aws_organizations_account" "personal" {
  name      = "tamas-szabo-personal"
  email     = var.account_emails["personal"]
  parent_id = aws_organizations_organizational_unit.personal.id
  role_name = "AWSControlTowerExecution"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }
}
