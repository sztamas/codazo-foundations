variable "bucket_name" {
  description = "Name of the private bucket holding the site's files (globally unique)."
  type        = string
}

variable "comment" {
  description = "Distribution comment, shown in the CloudFront console."
  type        = string
}

variable "noindex" {
  description = "Send X-Robots-Tag: noindex with every response, so search engines leave the site out. For non-production copies."
  type        = bool
  default     = false
}
