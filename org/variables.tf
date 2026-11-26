# Values live in terraform.tfvars (gitignored); see terraform.tfvars.example.

variable "management_account_id" {
  description = "Management account ID; the provider refuses to run against any other account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "management_account_id must be a 12-digit AWS account ID."
  }
}

variable "account_emails" {
  description = "Root email per account, keyed like the aws_organizations_account resources."
  type        = map(string)

  validation {
    condition     = alltrue([for e in values(var.account_emails) : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "Every value must be an email address."
  }
}
