variable "regions" {
  description = "Regions the account may use: the landing zone's governed regions. Region deny blocks the rest."
  type        = list(string)
  default     = ["eu-central-1", "us-east-1"]
}

variable "keep_default_vpcs" {
  description = "Let default VPCs exist without a warning. Only for sandbox, which keeps them for quick experiments."
  type        = bool
  default     = false
}
