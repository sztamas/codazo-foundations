# Chess games, moved here from the management account's tsz-chess-games (us-west-2) in
# Nov 2026, when management was emptied.

module "baseline" {
  source = "../../modules/account-baseline"

  # Sandbox keeps its default VPCs, for quick experiments.
  keep_default_vpcs = true
}

module "chess_games" {
  source = "../../modules/private-bucket"

  name = "tsz-chess-games"
}

output "bucket_name" {
  value = module.chess_games.id
}
