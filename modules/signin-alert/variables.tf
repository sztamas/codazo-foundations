variable "email" {
  description = "Address the alerts go to. Confirm the subscription with the token in AWS's email, not its link (docs/operations.md, Break-glass alert subscription)."
  type        = string
  sensitive   = true
}

variable "phone_numbers" {
  description = "Where SMS alerts go, in E.164 format. Each number must first be verified in the SNS SMS sandbox, in the topic's region (manual step, see docs/operations.md, Break-glass alert SMS)."
  type        = list(string)
  default     = []
  sensitive   = true

  validation {
    condition     = alltrue([for n in var.phone_numbers : can(regex("^\\+[1-9][0-9]{7,14}$", n))])
    error_message = "Every phone number must be in E.164 format, like +40700000000."
  }
}

variable "user_names" {
  description = "IAM users whose console sign-ins trigger an alert. Root sign-ins always do."
  type        = list(string)
}

variable "name" {
  description = "Name of the rule and the topic."
  type        = string
  default     = "console-signin-alert"
}
