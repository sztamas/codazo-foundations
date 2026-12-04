output "bucket_name" {
  description = "Bucket the site's files are uploaded to."
  value       = module.bucket.id
}

output "distribution_id" {
  description = "CloudFront distribution ID, for cache invalidations."
  value       = aws_cloudfront_distribution.this.id
}

output "distribution_arn" {
  description = "CloudFront distribution ARN, for IAM policies that may invalidate it."
  value       = aws_cloudfront_distribution.this.arn
}

output "certificate_validation_records" {
  description = "DNS records that prove control of the domain names to ACM, to add where the domain's DNS is hosted. Empty without domain_names."
  value = flatten([
    for cert in aws_acm_certificate.this : [
      for o in cert.domain_validation_options : {
        domain = o.domain_name
        name   = o.resource_record_name
        type   = o.resource_record_type
        value  = o.resource_record_value
      }
    ]
  ])
}

output "url" {
  description = "Where the site is served: the first domain name once it's served, otherwise the cloudfront.net domain."
  value       = var.serve_domain_names ? "https://${var.domain_names[0]}" : "https://${aws_cloudfront_distribution.this.domain_name}"
}

output "distribution_domain_name" {
  description = "The distribution's *.cloudfront.net domain name."
  value       = aws_cloudfront_distribution.this.domain_name
}
