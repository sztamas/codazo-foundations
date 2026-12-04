variable "bucket_name" {
  description = "Name of the private bucket holding the site's files (globally unique)."
  type        = string
}

variable "comment" {
  description = "Distribution comment, shown in the CloudFront console."
  type        = string
}

variable "domain_names" {
  description = "Custom domain names for the site; the first is the certificate's main name. Empty: no certificate."
  type        = list(string)
  default     = []
}

variable "serve_domain_names" {
  description = "Serve the site on domain_names, with their certificate. Turn on once the certificate is issued, after its validation records are in DNS."
  type        = bool
  default     = false

  validation {
    condition     = !var.serve_domain_names || length(var.domain_names) > 0
    error_message = "serve_domain_names needs domain_names."
  }
}

variable "noindex" {
  description = "Send X-Robots-Tag: noindex, nofollow with every response, so search engines leave the site out. For non-production copies."
  type        = bool
  default     = false
}
