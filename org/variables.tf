# Values live in terraform.tfvars (gitignored); see terraform.tfvars.example.

variable "account_ids" {
  description = "IDs of existing accounts, keyed management / log_archive / audit. Used for the provider guard and imports."
  type        = map(string)

  validation {
    condition     = alltrue([for id in values(var.account_ids) : can(regex("^[0-9]{12}$", id))])
    error_message = "Every value must be a 12-digit AWS account ID."
  }
}

variable "account_emails" {
  description = "Root email per account, keyed like the aws_organizations_account resources."
  type        = map(string)

  validation {
    condition     = alltrue([for e in values(var.account_emails) : can(regex("^[^@\\s]+@[^@\\s]+$", e))])
    error_message = "Every value must be an email address."
  }
}
