# Our own SCPs. Control Tower's aws-guardrails-* policies are managed by
# Control Tower and must not be touched here.

resource "aws_organizations_policy" "deny_leave_and_close" {
  name        = "DenyLeaveAndCloseAccount"
  description = "Prevents member accounts from leaving the organization and self closure"
  type        = "SERVICE_CONTROL_POLICY"

  content = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Deny"
      Action   = ["organizations:LeaveOrganization", "account:CloseAccount"]
      Resource = "*"
    }]
  })
}

resource "aws_organizations_policy_attachment" "deny_leave_and_close_root" {
  policy_id = aws_organizations_policy.deny_leave_and_close.id
  target_id = local.root_id
}

# No IAM users or long-lived credentials in member accounts: people use Identity Center,
# workloads use roles. Control Tower's own roles are exempt, so enrollment and baselines
# keep working. Not on Security: those accounts are Control Tower's, and Admins has no
# assignment there. Management is never affected by SCPs; break-glass lives there.
resource "aws_organizations_policy" "deny_iam_users" {
  name        = "DenyIAMUsersAndAccessKeys"
  description = "Prevents IAM users, console passwords and access keys in member accounts"
  type        = "SERVICE_CONTROL_POLICY"

  content = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "DenyIAMUsersAndAccessKeys"
      Effect = "Deny"
      Action = [
        "iam:CreateUser",
        "iam:CreateAccessKey",
        "iam:CreateLoginProfile",
      ]
      Resource = "*"
      # The exempt role names can't be claimed: Control Tower's mandatory control
      # AWS-GR_IAM_ROLE_CHANGE_PROHIBITED (on every OU) denies iam:CreateRole on
      # aws-controltower-*, *AWSControlTower* and stacksets-exec-* to everyone except
      # AWSControlTowerExecution and stacksets-exec-* roles.
      Condition = {
        ArnNotLike = {
          "aws:PrincipalArn" = [
            "arn:aws:iam::*:role/AWSControlTowerExecution",
            "arn:aws:iam::*:role/aws-controltower-*",
            "arn:aws:iam::*:role/stacksets-exec-*",
          ]
        }
      }
    }]
  })
}

resource "aws_organizations_policy_attachment" "deny_iam_users" {
  for_each = {
    workloads = aws_organizations_organizational_unit.workloads.id
    personal  = aws_organizations_organizational_unit.personal.id
    sandbox   = aws_organizations_organizational_unit.sandbox.id
  }

  policy_id = aws_organizations_policy.deny_iam_users.id
  target_id = each.value
}
