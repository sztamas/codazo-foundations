# Personal files, moved here from the management account's tsz-personal-files (eu-central-1)
# in Nov 2026, when management was emptied.

module "baseline" {
  source = "../../modules/account-baseline"
}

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
