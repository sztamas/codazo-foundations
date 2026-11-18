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
