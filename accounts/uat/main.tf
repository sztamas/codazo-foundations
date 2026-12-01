# codazo-uat: staging. Every change is deployed and checked here before it goes to prod.

module "baseline" {
  source = "../../modules/account-baseline"
}

# tamas-szabo.com, UAT copy. Content is deployed from the site and demo-app repos.
module "tamas_szabo_com" {
  source = "../../modules/static-site"

  bucket_name        = "tamas-szabo-com-uat"
  comment            = "tamas-szabo.com (UAT)"
  domain_names       = ["uat.tamas-szabo.com"]
  serve_domain_names = true
  noindex            = true # a copy of the public site; search engines should list only prod
}
