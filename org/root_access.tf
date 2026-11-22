# Centralized root access for member accounts (an IAM feature, trusted through Organizations;
# needs iam.amazonaws.com in organization.tf). Enabled by hand on 12 Oct 2026, imported 22 Nov.
#   RootCredentialsManagement: member root users have no password, keys or MFA, and password
#                              recovery is blocked, so only management's root can sign in.
#   RootSessions:              management can open a short (15 min), task-scoped root session in
#                              a member account (sts:AssumeRoot) for the few root-only tasks.

# import {
#  to = aws_iam_organizations_features.this
#   id = aws_organizations_organization.this.id
# }

resource "aws_iam_organizations_features" "this" {
  enabled_features = ["RootCredentialsManagement", "RootSessions"]

  depends_on = [aws_organizations_organization.this]
}
