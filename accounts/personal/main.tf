# Personal files, moved from tsz-personal-files (management, eu-central-1) in Phase 3.
# S3 buckets cannot be renamed, so the new name is permanent; the old one is free once the original is deleted.

resource "aws_s3_bucket" "personal_files" {
  bucket = "tsz-personal-files-eu"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id

  rule {
    id     = "archive-and-expire-old-versions"
    status = "Enabled"

    filter {}

    # Millisecond reads with no restore step. Objects under 128 KB stay in STANDARD (S3 default).
    transition {
      days          = 30
      storage_class = "GLACIER_IR"
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.personal_files]
}

data "aws_iam_policy_document" "personal_files" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.personal_files.arn,
      "${aws_s3_bucket.personal_files.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "personal_files" {
  bucket = aws_s3_bucket.personal_files.id
  policy = data.aws_iam_policy_document.personal_files.json

  depends_on = [aws_s3_bucket_public_access_block.personal_files]
}

output "bucket_name" {
  value = aws_s3_bucket.personal_files.id
}
