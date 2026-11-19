# Chess games, moved from tsz-chess-games (management, us-west-2) in Phase 3.
# S3 buckets cannot be renamed, so the new name is permanent; the old one is free once the original is deleted.

resource "aws_s3_bucket" "chess_games" {
  bucket = "tsz-chess-games-eu"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.chess_games]
}

data "aws_iam_policy_document" "chess_games" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.chess_games.arn,
      "${aws_s3_bucket.chess_games.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "chess_games" {
  bucket = aws_s3_bucket.chess_games.id
  policy = data.aws_iam_policy_document.chess_games.json

  depends_on = [aws_s3_bucket_public_access_block.chess_games]
}

output "bucket_name" {
  value = aws_s3_bucket.chess_games.id
}
