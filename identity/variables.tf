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

variable "group_members" {
  description = "Identity Center user names (UserName) per group: ReadOnly, Admins, Billing."
  type        = map(list(string))
  default     = {}

  validation {
    condition     = alltrue([for g in keys(var.group_members) : contains(["ReadOnly", "Admins", "Billing"], g)])
    error_message = "group_members keys must be ReadOnly, Admins or Billing."
  }
}
