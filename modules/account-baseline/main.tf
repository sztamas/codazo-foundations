# Account-level security settings for a member account, called from its accounts/<name>/
# folder. Management is deliberately left out, and log-archive and audit belong to Control
# Tower. They aren't settings of any one resource, so per-resource code can't cover them:
#   - S3 Block Public Access for the whole account, so a bucket made outside
#     modules/private-bucket (console, a quick test) can't be made public either;
#   - EBS encryption by default in the governed regions, so a new volume is encrypted
#     instead of being flagged afterwards by the AWS-GR_ENCRYPTED_VOLUMES control;
#   - a check that warns in every plan while a default VPC exists, unless the account
#     keeps them (sandbox). Deleting them stays a manual step: Terraform's default-VPC
#     resource adopts a VPC, it isn't built to delete one.
# Other regions are blocked by region deny, so they need none of this.
#
# Removing either resource would switch its setting off, hence prevent_destroy.

resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ebs_encryption_by_default" "this" {
  for_each = toset(var.regions)

  region  = each.key
  enabled = true

  lifecycle {
    prevent_destroy = true
  }
}

data "aws_vpcs" "default" {
  for_each = var.keep_default_vpcs ? toset([]) : toset(var.regions)

  region = each.key

  filter {
    name   = "is-default"
    values = ["true"]
  }
}

check "no_default_vpcs" {
  assert {
    condition = alltrue([for region, vpcs in data.aws_vpcs.default : length(vpcs.ids) == 0])
    error_message = format(
      "Default VPC in %s. Delete it (docs/operations.md, Adding a member account), or set keep_default_vpcs.",
      join(", ", [for region, vpcs in data.aws_vpcs.default : region if length(vpcs.ids) > 0]),
    )
  }
}
