# Personal files, moved from tsz-personal-files (management, eu-central-1) in Phase 3.

module "personal_files" {
  source = "../../modules/private-bucket"

  name                  = "tsz-personal-files"
  glacier_ir_after_days = 30

  # Keep overwritten or deleted versions for a year, against accidents.
  # This bucket is not the only copy: the files also live on one or more laptops. So no
  # Object Lock, replication or AWS Backup on top; losing the bucket means re-uploading.
  noncurrent_version_expiration_days = 365
}

output "bucket_name" {
  value = module.personal_files.id
}
