# Emergency access that keeps working when Identity Center is down: IAM and STS don't depend on it.
# Console only. The password and passkeys are set by hand, so they never reach Terraform state.
# From here it can assume AWSControlTowerExecution in any member account.

resource "aws_iam_user" "break_glass" {
  name = "break-glass"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_user_policy_attachment" "break_glass_admin" {
  user       = aws_iam_user.break_glass.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

data "aws_iam_policy_document" "break_glass_guard" {
  # A password alone can do nothing. The passkeys are registered, and there is no
  # password policy forcing a reset, so no MFA-setup exceptions are needed. Adding
  # or replacing a passkey works from a session that already has MFA. If every
  # passkey is lost, recover through the root user.
  statement {
    sid       = "DenyAllWithoutMFA"
    effect    = "Deny"
    actions   = ["*"]
    resources = ["*"]

    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["false"]
    }
  }

  # Console only: no long-lived keys for this user.
  statement {
    sid       = "DenyOwnAccessKeys"
    effect    = "Deny"
    actions   = ["iam:CreateAccessKey"]
    resources = [aws_iam_user.break_glass.arn]
  }
}

resource "aws_iam_user_policy" "break_glass_guard" {
  name   = "break-glass-guard"
  user   = aws_iam_user.break_glass.name
  policy = data.aws_iam_policy_document.break_glass_guard.json
}
