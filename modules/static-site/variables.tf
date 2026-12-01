variable "bucket_name" {
  description = "Name of the private bucket holding the site's files (globally unique)."
  type        = string
}

variable "comment" {
  description = "Distribution comment, shown in the CloudFront console."
  type        = string
}
