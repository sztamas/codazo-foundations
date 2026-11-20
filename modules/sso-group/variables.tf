variable "instance_arn" {
  description = "Identity Center instance ARN."
  type        = string
}

variable "identity_store_id" {
  description = "Identity Center identity store ID."
  type        = string
}

variable "name" {
  description = "Group name; also the permission set name unless permission_set_name is set."
  type        = string
}

variable "permission_set_name" {
  description = "Permission set name, when it differs from the group name."
  type        = string
  default     = null
}

variable "description" {
  description = "Permission set description."
  type        = string
}

variable "group_description" {
  description = "Group description."
  type        = string
}

variable "session_duration" {
  description = "Session length as an ISO 8601 duration, e.g. PT1H."
  type        = string
  default     = "PT1H"
}

variable "managed_policy_arns" {
  description = "AWS-managed policies attached to the permission set."
  type        = list(string)
  default     = []
}

variable "inline_policy" {
  description = "Optional inline policy JSON for the permission set."
  type        = string
  default     = null
}

variable "members" {
  description = "Identity Center user names (UserName) in the group."
  type        = list(string)
  default     = []
}

variable "account_ids" {
  description = "Accounts to assign the group to, keyed by account name."
  type        = map(string)
}
