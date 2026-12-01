# codazo-prod: production, for workloads that made it through UAT.

module "baseline" {
  source = "../../modules/account-baseline"
}

# tamas-szabo.com. Content is deployed from the site and demo-app repos.
module "tamas_szabo_com" {
  source = "../../modules/static-site"

  bucket_name        = "tamas-szabo-com-prod"
  comment            = "tamas-szabo.com"
  domain_names       = ["tamas-szabo.com", "www.tamas-szabo.com"]
  serve_domain_names = true
}
