# Remote state for every codazo-foundations folder, including this one.
# Locking uses S3-native lock files (use_lockfile = true), so no DynamoDB table.

module "tfstate" {
  source = "../modules/private-bucket"

  name              = "codazo-foundations-tfstate"
  lifecycle_rule_id = "expire-old-state-versions"
}
