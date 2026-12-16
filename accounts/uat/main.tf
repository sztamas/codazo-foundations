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

# GitHub Actions sign in to this account through OpenID Connect: each workflow run gets
# short-lived credentials for one role, and no access keys exist. AWS checks GitHub's
# certificate itself, so no thumbprint is needed.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# The tamas-szabo.com repo deploys the Hugo site here from next_release. Everything in
# the bucket except the demo apps: each app's own repo deploys demos/<name>/, while the
# site owns the /demos/ list page itself, so only demos/*/* is denied.
module "tamas_szabo_com_site_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "tamas-szabo-com-site-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/tamas-szabo.com"
  repository_ids    = { owner = 973139, repo = 1481793453 }
  branch            = "next_release"
  bucket_name       = module.tamas_szabo_com.bucket_name
  deny_prefixes     = ["demos/*/*"]
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The starting_hands repo deploys its demo app here from next_release, into its own
# folder only.
module "starting_hands_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "starting-hands-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/starting_hands"
  repository_ids    = { owner = 973139, repo = 41197566 }
  branch            = "next_release"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/startinghands/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The knightjumps repo deploys its demo app here from next_release, into its own folder
# only.
module "knightjumps_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "knightjumps-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/knightjumps"
  repository_ids    = { owner = 973139, repo = 12259233 }
  branch            = "next_release"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/knightjumps/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The mastermind repo deploys its demo app here from next_release, into its own folder
# only.
module "mastermind_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "mastermind-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/mastermind"
  repository_ids    = { owner = 973139, repo = 48656309 }
  branch            = "next_release"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/mastermind/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The tetris repo deploys its demo app here from next_release, into its own folder only.
module "tetris_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "tetris-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/tetris"
  repository_ids    = { owner = 973139, repo = 23035121 }
  branch            = "next_release"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/tetris/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}
