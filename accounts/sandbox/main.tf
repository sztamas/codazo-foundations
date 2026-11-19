# Chess games, moved from tsz-chess-games (management, us-west-2) in Phase 3.

module "chess_games" {
  source = "../../modules/private-bucket"

  name = "tsz-chess-games"
}

output "bucket_name" {
  value = module.chess_games.id
}
