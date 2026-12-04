variable "name" {
  description = "Role name."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the account's GitHub OIDC provider (token.actions.githubusercontent.com)."
  type        = string
}

variable "repository" {
  description = "GitHub repository allowed to assume the role, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repository))
    error_message = "repository must be owner/name."
  }
}

variable "repository_ids" {
  description = "GitHub's numeric owner and repository IDs, for repos whose OIDC tokens use the immutable subject format (repo:owner@ID/name@ID). Null: the classic format (repo:owner/name)."
  type = object({
    owner = number
    repo  = number
  })
  default = null
}

variable "branch" {
  description = "The only branch whose workflow runs may assume the role."
  type        = string
}

variable "bucket_name" {
  description = "Bucket the role deploys into."
  type        = string
}

variable "write_prefix" {
  description = "Key prefix the role may list and write, e.g. demos/tetris/. Empty: the whole bucket."
  type        = string
  default     = ""

  validation {
    condition     = var.write_prefix == "" || endswith(var.write_prefix, "/")
    error_message = "write_prefix must be empty or end with /."
  }
}

variable "deny_prefixes" {
  description = "Key patterns the role may never write or delete, e.g. demos/*/*. An explicit deny, stronger than any allow."
  type        = list(string)
  default     = []
}

variable "distribution_arn" {
  description = "CloudFront distribution the role may invalidate."
  type        = string
}
