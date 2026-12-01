output "tamas_szabo_com_bucket" {
  description = "Bucket for the UAT copy of tamas-szabo.com."
  value       = module.tamas_szabo_com.bucket_name
}

output "tamas_szabo_com_distribution_id" {
  description = "CloudFront distribution ID of the UAT site, for invalidations."
  value       = module.tamas_szabo_com.distribution_id
}

output "tamas_szabo_com_certificate_validation" {
  description = "CNAME records to add at Porkbun so ACM can validate the uat.tamas-szabo.com certificate."
  value       = module.tamas_szabo_com.certificate_validation_records
}

output "tamas_szabo_com_url" {
  description = "Where the UAT site is served until it gets its own domain."
  value       = "https://${module.tamas_szabo_com.distribution_domain_name}"
}
