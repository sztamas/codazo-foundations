variable "management_account_id" {
  description = "The codazo-management account ID."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "management_account_id must be a 12-digit AWS account ID."
  }
}

variable "alert_email" {
  description = "Where sign-in alerts for root and the break-glass user go."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be an email address."
  }
}

variable "read_only_members" {
  description = "Identity Center user names (UserName) in the ReadOnly group."
  type        = list(string)
  default     = []
}
