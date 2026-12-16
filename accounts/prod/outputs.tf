output "tamas_szabo_com_bucket" {
  description = "Bucket for tamas-szabo.com."
  value       = module.tamas_szabo_com.bucket_name
}

output "tamas_szabo_com_distribution_id" {
  description = "CloudFront distribution ID of tamas-szabo.com, for invalidations."
  value       = module.tamas_szabo_com.distribution_id
}

output "tamas_szabo_com_certificate_validation" {
  description = "CNAME records to add at Porkbun so ACM can validate the tamas-szabo.com and www certificate."
  value       = module.tamas_szabo_com.certificate_validation_records
}

output "tamas_szabo_com_cloudfront_domain" {
  description = "The distribution's own domain: the target of the apex ALIAS and the www CNAME at Porkbun. It serves the site too."
  value       = module.tamas_szabo_com.distribution_domain_name
}

output "tamas_szabo_com_url" {
  description = "Where tamas-szabo.com is served."
  value       = module.tamas_szabo_com.url
}

output "tamas_szabo_com_site_deploy_role_arn" {
  description = "Role the tamas-szabo.com repo's workflow assumes to deploy to prod (role-to-assume)."
  value       = module.tamas_szabo_com_site_deploy.role_arn
}

output "starting_hands_deploy_role_arn" {
  description = "Role the starting_hands repo's workflow assumes to deploy to prod (role-to-assume)."
  value       = module.starting_hands_deploy.role_arn
}

output "knightjumps_deploy_role_arn" {
  description = "Role the knightjumps repo's workflow assumes to deploy to prod (role-to-assume)."
  value       = module.knightjumps_deploy.role_arn
}

output "mastermind_deploy_role_arn" {
  description = "Role the mastermind repo's workflow assumes to deploy to prod (role-to-assume)."
  value       = module.mastermind_deploy.role_arn
}

output "tetris_deploy_role_arn" {
  description = "Role the tetris repo's workflow assumes to deploy to prod (role-to-assume)."
  value       = module.tetris_deploy.role_arn
}
