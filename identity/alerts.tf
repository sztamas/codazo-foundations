# Email and SMS on every console sign-in (successful or not) by root or the break-glass user, on any
# region being enabled or disabled, on any IAM user, access key or console password being
# created or changed in management, and on any trail in management being stopped, deleted or
# changed, from any enabled region.

module "signin_alert" {
  source = "../modules/signin-alert"

  email         = var.alert_email
  phone_numbers = var.alert_phone_numbers
  user_names    = [aws_iam_user.break_glass.name]
}

# Account-level SMS settings for management, in the provider's region, so they cover every SMS
# this account sends, not only the alerts. Transactional for the better delivery an alert needs;
# the spend limit (USD) caps the damage if the topic is ever abused. Once it's reached, SMS
# stops until the next month and email carries the alerts alone.
resource "aws_sns_sms_preferences" "this" {
  default_sms_type    = "Transactional"
  monthly_spend_limit = 1

  # SMS fails silently otherwise: the topic only counts a failure, with no reason. Logs
  # every SMS (there are a handful a year) to sns/<region>/<account>/DirectPublishToPhoneNumber,
  # with failures in .../Failure; SNS creates the log groups itself.
  delivery_status_iam_role_arn          = aws_iam_role.sms_delivery_status.arn
  delivery_status_success_sampling_rate = "100"
}

data "aws_iam_policy_document" "sms_delivery_status_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["sns.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.management_account_id]
    }
  }
}

resource "aws_iam_role" "sms_delivery_status" {
  name               = "sns-sms-delivery-status"
  description        = "SNS: write SMS delivery status to CloudWatch Logs"
  assume_role_policy = data.aws_iam_policy_document.sms_delivery_status_trust.json
}

data "aws_iam_policy_document" "sms_delivery_status" {
  statement {
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:PutMetricFilter",
      "logs:PutRetentionPolicy",
    ]
    resources = ["arn:aws:logs:*:${var.management_account_id}:log-group:sns/*"]
  }
}

resource "aws_iam_role_policy" "sms_delivery_status" {
  name   = "write-sns-logs"
  role   = aws_iam_role.sms_delivery_status.id
  policy = data.aws_iam_policy_document.sms_delivery_status.json
}

# Twice a year, a reminder to test break-glass. Emergency access mostly fails from
# neglect (a lost passkey, a forgotten password), and the test's sign-in alert
# confirms it was done. Uses the sign-in alert's topic, so it arrives by email and SMS.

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

    # One SMS part: the steps live in docs/operations.md, so they can't drift apart.
    input = "Time to test break-glass: codazo-foundations docs/operations.md, Testing break-glass."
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
