# A static website: a private S3 bucket served only through CloudFront (origin access
# control). The bucket is never public: the account baseline blocks that, and so does
# the CT.S3.PV.4 resource control policy, which lets in only principals inside the
# organization and AWS service principals such as CloudFront's.
#
# For now it serves on the distribution's own *.cloudfront.net domain. A custom domain
# and its ACM certificate (us-east-1) come next.

module "bucket" {
  source = "../private-bucket"

  name                               = var.bucket_name
  noncurrent_version_expiration_days = 30

  additional_policy_documents = [data.aws_iam_policy_document.cloudfront_read.json]
}

# Only this distribution may read, and only objects: no s3:ListBucket, so a missing
# file returns 403 rather than revealing what exists.
data "aws_iam_policy_document" "cloudfront_read" {
  statement {
    sid       = "CloudFrontRead"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${var.bucket_name}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.this.arn]
    }
  }
}

resource "aws_cloudfront_origin_access_control" "this" {
  name                              = var.bucket_name
  description                       = "Signed requests from CloudFront to ${var.bucket_name}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_function" "index_rewrite" {
  name    = "${var.bucket_name}-index-rewrite"
  comment = "index.html for directory paths, trailing-slash redirects"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/index-rewrite.js")
}

# AWS managed policies, looked up by name rather than by ID.
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_response_headers_policy" "security_headers" {
  name = "Managed-SecurityHeadersPolicy"
}

resource "aws_cloudfront_distribution" "this" {
  enabled             = true
  comment             = var.comment
  default_root_object = "index.html"
  http_version        = "http2and3"
  is_ipv6_enabled     = true
  price_class         = "PriceClass_100" # North America and Europe, Bucharest included

  origin {
    origin_id                = "s3"
    domain_name              = module.bucket.regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.this.id
  }

  default_cache_behavior {
    target_origin_id           = "s3"
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.optimized.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security_headers.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.index_rewrite.arn
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
