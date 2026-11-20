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
  # A password alone can only set up MFA and change itself; everything else needs MFA.
  statement {
    sid    = "DenyAllWithoutMFA"
    effect = "Deny"
    not_actions = [
      "iam:ChangePassword",
      "iam:CreateVirtualMFADevice",
      "iam:EnableMFADevice",
      "iam:GetAccountPasswordPolicy",
      "iam:GetMFADevice",
      "iam:GetUser",
      "iam:ListMFADevices",
      "iam:ListVirtualMFADevices",
      "iam:ResyncMFADevice",
      "sts:GetSessionToken",
    ]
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
