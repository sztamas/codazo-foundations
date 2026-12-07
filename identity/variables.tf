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

variable "alert_phone_numbers" {
  description = "Where SMS alerts for root and the break-glass user go, in E.164 format. Each number must first be verified in the SNS SMS sandbox (docs/operations.md, Break-glass alert SMS)."
  type        = list(string)
  default     = []
  sensitive   = true

  validation {
    condition     = alltrue([for n in var.alert_phone_numbers : can(regex("^\\+[1-9][0-9]{7,14}$", n))])
    error_message = "Every alert phone number must be in E.164 format, like +40700000000."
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

  # The agent user's only group is ReadOnly, set in agent.tf.
  validation {
    condition     = !contains(flatten(values(var.group_members)), "agent")
    error_message = "The agent user must not be in group_members; its ReadOnly membership is in agent.tf."
  }
}

variable "agent_email" {
  description = "Email of the Identity Center agent user: where its password setup and reset emails go."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.agent_email))
    error_message = "agent_email must be an email address."
  }
}
