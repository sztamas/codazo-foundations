# Monthly cost budgets: one for the whole organization (consolidated billing) and one per
# account, so an alert says which account went over. Alerts at 85% and 100% of actual spend,
# and when the month's forecast passes 100%. Credits and refunds are excluded, so they can't
# hide real spend.

data "aws_organizations_organization" "this" {}

locals {
  account_ids = { for a in data.aws_organizations_organization.this.accounts : a.name => a.id if a.state == "ACTIVE" }

  # USD per month. Alert thresholds, not caps.
  account_budgets = {
    "codazo-management"    = 3
    "codazo-prod"          = 5
    "codazo-uat"           = 3
    "codazo-sandbox"       = 3
    "tamas-szabo-personal" = 3
    "log-archive"          = 2
    "audit"                = 2
  }

  # The default billing view: this account's costs, plus member accounts' for management.
  billing_view_arn = "arn:aws:billing::${var.management_account_id}:billingview/primary"

  notifications = [
    { type = "ACTUAL", threshold = 85 },
    { type = "ACTUAL", threshold = 100 },
    { type = "FORECASTED", threshold = 100 },
  ]
}

# Set up by hand in Oct 2026, before Terraform; imported, name kept.
resource "aws_budgets_budget" "org" {
  name              = "My Monthly Cost Budget"
  budget_type       = "COST"
  limit_amount      = "10.0"
  limit_unit        = "USD"
  metrics           = ["UnblendedCost"]
  billing_view_arn  = local.billing_view_arn
  time_unit         = "MONTHLY"
  time_period_start = "2026-10-01_00:00"

  filter_expression {
    not {
      dimensions {
        key    = "RECORD_TYPE"
        values = ["Credit", "Refund"]
      }
    }
  }

  dynamic "notification" {
    for_each = local.notifications

    content {
      notification_type          = notification.value.type
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.threshold
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}

resource "aws_budgets_budget" "account" {
  for_each = local.account_budgets

  name             = "account-${each.key}"
  budget_type      = "COST"
  limit_amount     = format("%.1f", each.value)
  limit_unit       = "USD"
  metrics          = ["UnblendedCost"]
  billing_view_arn = local.billing_view_arn
  time_unit        = "MONTHLY"

  filter_expression {
    and {
      dimensions {
        key    = "LINKED_ACCOUNT"
        values = [local.account_ids[each.key]]
      }
    }
    and {
      not {
        dimensions {
          key    = "RECORD_TYPE"
          values = ["Credit", "Refund"]
        }
      }
    }
  }

  dynamic "notification" {
    for_each = local.notifications

    content {
      notification_type          = notification.value.type
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.threshold
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = [var.alert_email]
    }
  }
}

# A new account gets no budget until it's added to local.account_budgets, and nothing else
# would say so. A budget for an account that doesn't exist fails the plan already.
locals {
  accounts_without_budget = sort(setsubtract(keys(local.account_ids), keys(local.account_budgets)))
}

check "every_account_has_a_budget" {
  assert {
    condition     = length(local.accounts_without_budget) == 0
    error_message = "No budget for ${join(", ", local.accounts_without_budget)}. Add it to local.account_budgets in billing/budgets.tf."
  }
}
