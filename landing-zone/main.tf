# Control Tower landing zone, launched in the console on 17 Nov 2026 and imported.
# Home region eu-central-1 is fixed by the provider region and cannot change.
# The four integration baselines (IdentityCenter, LogArchive, CentralConfig,
# CentralSecurityRoles) are created from this manifest; they are not managed separately.

resource "aws_controltower_landing_zone" "this" {
  version           = "4.0"
  remediation_types = ["INHERITANCE_DRIFT"]

  manifest_json = jsonencode({
    governedRegions = ["eu-central-1", "us-east-1"]

    accessManagement = {
      enabled = true # Control Tower manages Identity Center
    }

    backup = {
      enabled = false
    }

    centralizedLogging = {
      accountId = var.log_archive_account_id
      enabled   = true
      configurations = {
        loggingBucket       = { retentionDays = 365 }
        accessLoggingBucket = { retentionDays = 365 }
      }
    }

    config = {
      accountId = var.audit_account_id
      enabled   = true
      configurations = {
        loggingBucket       = { retentionDays = 365 }
        accessLoggingBucket = { retentionDays = 365 }
      }
    }

    securityRoles = {
      accountId = var.audit_account_id
      enabled   = true
    }
  })

  lifecycle {
    prevent_destroy = true
  }
}
