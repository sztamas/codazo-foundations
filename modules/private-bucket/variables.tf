variable "name" {
  description = "Bucket name (globally unique)."
  type        = string
}

variable "lifecycle_rule_id" {
  description = "ID of the single lifecycle rule."
  type        = string
  default     = "expire-old-versions"
}

variable "glacier_ir_after_days" {
  description = "Move current objects to Glacier Instant Retrieval after this many days. Null keeps them in STANDARD."
  type        = number
  default     = null
}

variable "noncurrent_version_expiration_days" {
  description = "Delete old object versions this many days after they are replaced or deleted."
  type        = number
  default     = 90
}

variable "additional_policy_documents" {
  description = "Extra bucket policy JSON documents, merged into the bucket policy. Statement Sids must be unique."
  type        = list(string)
  default     = []
}
