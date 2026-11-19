# Personal files, moved from tsz-personal-files (management, eu-central-1) in Phase 3.

module "personal_files_eu" {
  source = "../../modules/private-bucket"

  name                  = "tsz-personal-files-eu"
  lifecycle_rule_id     = "archive-and-expire-old-versions"
  glacier_ir_after_days = 30
}

output "bucket_name" {
  value = module.personal_files_eu.id
}
