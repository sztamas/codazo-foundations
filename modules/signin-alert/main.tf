# Central alerts: EventBridge rules -> SNS topic -> email and SMS, in the provider's region.
# Two channels on different providers and devices, so a spam filter, a full mailbox or an
# outage on one doesn't silence an alert.
#  - console sign-in by root or the listed IAM users (successful or not)
#  - a region enabled or disabled, for this account or a member (account:EnableRegion/DisableRegion)
#  - an IAM user, access key or console password created or changed in this account
#  - a trail in this account stopped, deleted or changed
# EventBridge gets these CloudTrail events only while a trail is logging; here that is
# Control Tower's organization trail. They are logged in different regions (root sign-ins in
# us-east-1, us-east-2 or us-west-2, IAM-user sign-ins depending on the endpoint, region
# changes and IAM calls in us-east-1, trail calls in the trail's home region), so
# forwarder.tf sends matches from every other enabled region here.

locals {
  signin_pattern = {
    "detail-type" = ["AWS Console Sign In via CloudTrail"]
    detail = {
      eventName = ["ConsoleLogin"]
      "$or" = [
        { userIdentity = { type = ["Root"] } },
        { userIdentity = { type = ["IAMUser"], userName = var.user_names } },
      ]
    }
  }

  region_change_pattern = {
    source        = ["aws.account"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["EnableRegion", "DisableRegion"]
    }
  }

  # Break-glass is meant to be the only IAM user, and SCPs don't reach this account, so any of
  # these is either a deliberate change or a stolen admin session making itself permanent.
  iam_credentials_pattern = {
    source        = ["aws.iam"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["CreateUser", "CreateAccessKey", "CreateLoginProfile", "UpdateLoginProfile"]
    }
  }

  # Stopping the organization trail would also silence every alert here, so this one comes
  # first: the StopLogging call itself is logged while the trail still runs. Control Tower
  # calls UpdateTrail and PutEventSelectors itself when the landing zone is updated.
  trail_tamper_pattern = {
    source        = ["aws.cloudtrail"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventName = ["StopLogging", "DeleteTrail", "UpdateTrail", "PutEventSelectors"]
    }
  }

  event_pattern = jsonencode(local.signin_pattern)
  forward_pattern = jsonencode({ "$or" = [
    local.signin_pattern,
    local.region_change_pattern,
    local.iam_credentials_pattern,
    local.trail_tamper_pattern,
  ] })
}

resource "aws_cloudwatch_event_rule" "this" {
  name          = var.name
  description   = "Console sign-in by root or ${join(", ", var.user_names)}"
  event_pattern = local.event_pattern
}

resource "aws_cloudwatch_event_target" "this" {
  rule = aws_cloudwatch_event_rule.this.name
  arn  = aws_sns_topic.this.arn

  input_transformer {
    input_paths = {
      account = "$.account"
      ip      = "$.detail.sourceIPAddress"
      mfa     = "$.detail.additionalEventData.MFAUsed"
      region  = "$.region"
      result  = "$.detail.responseElements.ConsoleLogin"
      time    = "$.time"
      type    = "$.detail.userIdentity.type"
      user    = "$.detail.userIdentity.userName"
    }
    input_template = "\"Console sign-in <result>: <type> <user> in account <account>, from <ip> at <time>. MFA used: <mfa>. Region: <region>.\""
  }
}

resource "aws_cloudwatch_event_rule" "region_change" {
  name          = "${var.name}-region-change"
  description   = "A region enabled or disabled for this account or a member account"
  event_pattern = jsonencode(local.region_change_pattern)
}

resource "aws_cloudwatch_event_target" "region_change" {
  rule = aws_cloudwatch_event_rule.region_change.name
  arn  = aws_sns_topic.this.arn

  # AccountId is set only when the change targets a member account.
  input_transformer {
    input_paths = {
      account        = "$.account"
      action         = "$.detail.eventName"
      error          = "$.detail.errorCode"
      ip             = "$.detail.sourceIPAddress"
      region_name    = "$.detail.requestParameters.RegionName"
      target_account = "$.detail.requestParameters.AccountId"
      time           = "$.time"
      who            = "$.detail.userIdentity.arn"
    }
    input_template = "\"<action> <region_name> in account <account> (member account: <target_account>), by <who> from <ip> at <time>. Error code, if it failed: <error>.\""
  }
}

resource "aws_cloudwatch_event_rule" "iam_credentials" {
  name          = "${var.name}-iam-credentials"
  description   = "An IAM user, access key or console password created or changed in this account"
  event_pattern = jsonencode(local.iam_credentials_pattern)
}

resource "aws_cloudwatch_event_target" "iam_credentials" {
  rule = aws_cloudwatch_event_rule.iam_credentials.name
  arn  = aws_sns_topic.this.arn

  # userName is missing when a caller creates an access key for itself.
  input_transformer {
    input_paths = {
      account = "$.account"
      action  = "$.detail.eventName"
      error   = "$.detail.errorCode"
      ip      = "$.detail.sourceIPAddress"
      time    = "$.time"
      user    = "$.detail.requestParameters.userName"
      who     = "$.detail.userIdentity.arn"
    }
    input_template = "\"IAM <action> in account <account> for user <user> (empty: the caller itself), by <who> from <ip> at <time>. Error code, if it failed: <error>.\""
  }
}

resource "aws_cloudwatch_event_rule" "trail_tamper" {
  name          = "${var.name}-trail-tamper"
  description   = "A trail in this account stopped, deleted or changed"
  event_pattern = jsonencode(local.trail_tamper_pattern)
}

resource "aws_cloudwatch_event_target" "trail_tamper" {
  rule = aws_cloudwatch_event_rule.trail_tamper.name
  arn  = aws_sns_topic.this.arn

  # The trail is called "name" in most calls but "trailName" in PutEventSelectors, as an ARN
  # or a name.
  input_transformer {
    input_paths = {
      account   = "$.account"
      action    = "$.detail.eventName"
      error     = "$.detail.errorCode"
      ip        = "$.detail.sourceIPAddress"
      region    = "$.region"
      time      = "$.time"
      trail     = "$.detail.requestParameters.name"
      trail_sel = "$.detail.requestParameters.trailName"
      who       = "$.detail.userIdentity.arn"
    }
    input_template = "\"CloudTrail <action> on trail <trail><trail_sel> in account <account>, region <region>, by <who> from <ip> at <time>. Error code, if it failed: <error>.\""
  }
}

# No KMS on the topic: EventBridge can't publish to a topic encrypted with the AWS-managed SNS key.
resource "aws_sns_topic" "this" {
  name = var.name
}

data "aws_iam_policy_document" "topic" {
  statement {
    sid     = "AllowEventBridgePublish"
    effect  = "Allow"
    actions = ["sns:Publish"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    resources = [aws_sns_topic.this.arn]

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values = [
        aws_cloudwatch_event_rule.this.arn,
        aws_cloudwatch_event_rule.region_change.arn,
        aws_cloudwatch_event_rule.iam_credentials.arn,
        aws_cloudwatch_event_rule.trail_tamper.arn,
      ]
    }
  }
}

resource "aws_sns_topic_policy" "this" {
  arn    = aws_sns_topic.this.arn
  policy = data.aws_iam_policy_document.topic.json
}

# Confirm by hand with --authenticate-on-unsubscribe true (docs/operations.md, Break-glass alert subscription);
# otherwise the unsubscribe link in every email can silence the alerts. Terraform can't
# confirm email subscriptions, so the check below only warns.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.this.arn
  protocol  = "email"
  endpoint  = var.email
}

check "unsubscribe_needs_auth" {
  assert {
    condition     = aws_sns_topic_subscription.email.confirmation_was_authenticated
    error_message = "The alert email subscription isn't confirmed with authentication, so its unsubscribe link works for anyone. Re-confirm it with --authenticate-on-unsubscribe true (docs/operations.md, Break-glass alert subscription)."
  }
}

# count, not for_each: Terraform refuses sensitive for_each keys, and only the number of
# subscriptions is made non-sensitive here, never the numbers. SMS subscriptions need no
# confirmation, so the replacements caused by removing a number from the middle are harmless.
# Replying STOP to an alert opts the number out account-wide and SMS stops without an error
# (docs/operations.md, Break-glass alert SMS).
resource "aws_sns_topic_subscription" "sms" {
  count = nonsensitive(length(var.phone_numbers))

  topic_arn = aws_sns_topic.this.arn
  protocol  = "sms"
  endpoint  = var.phone_numbers[count.index]
}
