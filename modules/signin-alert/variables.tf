variable "email" {
  description = "Address the alerts go to. Confirm the subscription with the token in AWS's email, not its link (docs/operations.md, Break-glass alert subscription)."
  type        = string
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
