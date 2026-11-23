# Personal files, moved from tsz-personal-files (management, eu-central-1) in Phase 3.

module "personal_files" {
  source = "../../modules/private-bucket"

  name                  = "tsz-personal-files"
  glacier_ir_after_days = 30

  # Personal files are irreplaceable: keep overwritten or deleted versions for a year.
  noncurrent_version_expiration_days = 365
}

output "bucket_name" {
  value = module.personal_files.id
}
