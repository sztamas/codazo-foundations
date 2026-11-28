# Registering an OU with Control Tower = enabling AWSControlTowerBaseline on it.
# This enrolls the accounts already in the OU. The Security OU is governed by the
# landing zone itself and is not listed here.
#
# Baseline 5.0 is the version compatible with landing zone 4.0. Because the landing
# zone manages Identity Center (accessManagement), each registration references the
# IdentityCenterBaseline enabled on the management account.

locals {
  controltower_region = "eu-central-1"

  # Bump with each landing zone upgrade (docs/operations.md, Upgrades).
  baseline_version = "5.0"

  # Catalog ID: the same in every landing zone.
  aws_controltower_baseline_arn = "arn:aws:controltower:${local.controltower_region}::baseline/17BSJV3IGJ2QSGA2"

  # The IdentityCenterBaseline the landing zone enabled on the management account. The ID at the
  # end belongs to this landing zone; yours will differ. To find it:
  #
  #   IDC_CATALOG_ARN=$(aws controltower list-baselines --region eu-central-1 \
  #     --query "baselines[?name=='IdentityCenterBaseline'].arn" --output text)
  #   aws controltower list-enabled-baselines --region eu-central-1 \
  #     --filter "baselineIdentifiers=${IDC_CATALOG_ARN}" \
  #     --query "enabledBaselines[].arn" --output text
  identity_center_baseline_arn = "arn:aws:controltower:${local.controltower_region}:${var.management_account_id}:enabledbaseline/XANOT3T1KKI610GIR"

  registered_ous = {
    workloads = aws_organizations_organizational_unit.workloads.arn
    personal  = aws_organizations_organizational_unit.personal.arn
    sandbox   = aws_organizations_organizational_unit.sandbox.arn
  }
}

resource "aws_controltower_baseline" "ou" {
  for_each = local.registered_ous

  baseline_identifier = local.aws_controltower_baseline_arn
  baseline_version    = local.baseline_version
  target_identifier   = each.value

  parameters {
    key   = "IdentityCenterEnabledBaselineArn"
    value = local.identity_center_baseline_arn
  }

  timeouts {
    create = "60m"
    update = "60m"
  }

  lifecycle {
    prevent_destroy = true
  }
}
