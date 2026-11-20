variable "email" {
  description = "Address the alerts go to. The subscription must be confirmed from the email AWS sends."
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
