# Email on every console sign-in (successful or not) by root or the break-glass user, on any
# region being enabled or disabled, and on any IAM user, access key or console password being
# created or changed in management, from any enabled region.

module "signin_alert" {
  source = "../modules/signin-alert"

  email      = var.alert_email
  user_names = [aws_iam_user.break_glass.name]
}

# Twice a year, a reminder to test break-glass. Emergency access mostly fails from
# neglect (a lost passkey, a forgotten password), and the test's sign-in alert
# confirms it was done. Uses the sign-in alert's topic and its confirmed email.

resource "aws_scheduler_schedule" "break_glass_test_reminder" {
  name        = "break-glass-test-reminder"
  description = "Reminder to test the break-glass user"

  # 1 May and 1 November, 07:00 UTC.
  schedule_expression = "cron(0 7 1 5,11 ? *)"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = module.signin_alert.topic_arn
    role_arn = aws_iam_role.break_glass_test_reminder.arn

    input = join("\n", [
      "Time to test break-glass.",
      "1) Sign in to the management account as the IAM user break-glass, with a passkey.",
      "2) Open IAM to check access.",
      "3) Switch role into codazo-sandbox: AWSControlTowerExecution.",
      "4) Check the sign-in alert email arrived (MFA used: Yes).",
      "5) Update the last-tested date in codazo-foundations docs/operations.md.",
      "If a passkey is lost, replace it now, from a session that still has MFA.",
    ])
  }
}

data "aws_iam_policy_document" "break_glass_test_reminder_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.management_account_id]
    }
  }
}

resource "aws_iam_role" "break_glass_test_reminder" {
  name               = "break-glass-test-reminder-scheduler"
  description        = "EventBridge Scheduler: publish the break-glass test reminder"
  assume_role_policy = data.aws_iam_policy_document.break_glass_test_reminder_trust.json
}

data "aws_iam_policy_document" "break_glass_test_reminder" {
  statement {
    actions   = ["sns:Publish"]
    resources = [module.signin_alert.topic_arn]
  }
}

resource "aws_iam_role_policy" "break_glass_test_reminder" {
  name   = "publish-reminder"
  role   = aws_iam_role.break_glass_test_reminder.id
  policy = data.aws_iam_policy_document.break_glass_test_reminder.json
}
