# One rule per other enabled region, forwarding matching events (all four alerts) to the central
# region's default event bus, where the rule in main.tf picks them up.
# Regions enabled later get a forwarder on the next apply.

data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "aws_regions" "enabled" {}

locals {
  central_region  = data.aws_region.current.region
  forward_regions = setsubtract(data.aws_regions.enabled.names, [local.central_region])
  central_bus_arn = "arn:aws:events:${local.central_region}:${data.aws_caller_identity.current.account_id}:event-bus/default"
}

data "aws_iam_policy_document" "forwarder_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "forwarder" {
  name               = "${var.name}-forwarder"
  assume_role_policy = data.aws_iam_policy_document.forwarder_trust.json
}

data "aws_iam_policy_document" "forwarder" {
  statement {
    actions   = ["events:PutEvents"]
    resources = [local.central_bus_arn]
  }
}

resource "aws_iam_role_policy" "forwarder" {
  name   = "put-events-to-${local.central_region}"
  role   = aws_iam_role.forwarder.id
  policy = data.aws_iam_policy_document.forwarder.json
}

resource "aws_cloudwatch_event_rule" "forward" {
  for_each = local.forward_regions

  region        = each.key
  name          = "${var.name}-forward"
  description   = "Forward console sign-ins by root or ${join(", ", var.user_names)}, region changes, IAM user credential changes and trail changes, to ${local.central_region}"
  event_pattern = local.forward_pattern
}

resource "aws_cloudwatch_event_target" "forward" {
  for_each = local.forward_regions

  region   = each.key
  rule     = aws_cloudwatch_event_rule.forward[each.key].name
  arn      = local.central_bus_arn
  role_arn = aws_iam_role.forwarder.arn
}
