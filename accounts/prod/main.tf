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

# GitHub Actions sign in to this account through OpenID Connect: each workflow run gets
# short-lived credentials for one role, and no access keys exist. AWS checks GitHub's
# certificate itself, so no thumbprint is needed.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# The tamas-szabo.com repo deploys the Hugo site here from main, after it was checked on
# UAT. Everything in the bucket except the demo apps: each app's own repo deploys
# demos/<name>/, while the site owns the /demos/ list page itself, so only demos/*/* is
# denied.
module "tamas_szabo_com_site_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "tamas-szabo-com-site-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/tamas-szabo.com"
  repository_ids    = { owner = 973139, repo = 1481793453 }
  branch            = "main"
  bucket_name       = module.tamas_szabo_com.bucket_name
  deny_prefixes     = ["demos/*/*"]
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The starting_hands repo deploys its demo app here from master, after it was checked
# on UAT, into its own folder only. master, not main: the repo's default branch.
module "starting_hands_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "starting-hands-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/starting_hands"
  repository_ids    = { owner = 973139, repo = 41197566 }
  branch            = "master"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/startinghands/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The knightjumps repo deploys its demo app here from master, after it was checked on
# UAT, into its own folder only. master, not main: the repo's default branch.
module "knightjumps_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "knightjumps-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/knightjumps"
  repository_ids    = { owner = 973139, repo = 12259233 }
  branch            = "master"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/knightjumps/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The mastermind repo deploys its demo app here from master, after it was checked on
# UAT, into its own folder only. master, not main: the repo's default branch.
module "mastermind_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "mastermind-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/mastermind"
  repository_ids    = { owner = 973139, repo = 48656309 }
  branch            = "master"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/mastermind/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}

# The tetris repo deploys its demo app here from master, after it was checked on UAT,
# into its own folder only. master, not main: the repo's default branch.
module "tetris_deploy" {
  source = "../../modules/github-deploy-role"

  name              = "tetris-deploy"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "sztamas/tetris"
  repository_ids    = { owner = 973139, repo = 23035121 }
  branch            = "master"
  bucket_name       = module.tamas_szabo_com.bucket_name
  write_prefix      = "demos/tetris/"
  distribution_arn  = module.tamas_szabo_com.distribution_arn
}
