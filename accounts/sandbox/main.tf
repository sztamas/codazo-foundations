# Chess games, moved from tsz-chess-games (management, us-west-2) in Phase 3.

module "chess_games_eu" {
  source = "../../modules/private-bucket"

  name = "tsz-chess-games-eu"
}

output "bucket_name" {
  value = module.chess_games_eu.id
}
