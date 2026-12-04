# A static website: a private S3 bucket served only through CloudFront (origin access
# control). The bucket is never public: the account baseline blocks that, and so does
# the CT.S3.PV.4 resource control policy, which lets in only principals inside the
# organization and AWS service principals such as CloudFront's.
#
# It serves on the distribution's own *.cloudfront.net domain. With domain_names set,
# it also gets an ACM certificate for them, validated through DNS records added by
# hand where the domain's DNS is hosted. Once the certificate is issued,
# serve_domain_names attaches it and the names to the distribution.

module "bucket" {
  source = "../private-bucket"

  name                               = var.bucket_name
  noncurrent_version_expiration_days = 30

  additional_policy_documents = [local.cloudfront_read_policy]
}

# Only this distribution may read, and only objects: no s3:ListBucket, so the bucket
# can never return a listing of its files. Without it, S3 answers a missing file with
# 403, which the distribution shows as the site's 404 page.
#
# jsonencode, not an aws_iam_policy_document data source: a data source that refers
# to the distribution is read only at apply time whenever the distribution has a
# change pending, so every such plan showed the bucket policy as replaced by an
# unknown value, though its content never changed.
locals {
  cloudfront_read_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "CloudFrontRead"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::${var.bucket_name}/*"
      Condition = {
        StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.this.arn }
      }
    }]
  })
}

# CloudFront takes certificates only from us-east-1. ACM renews it automatically
# while the validation records stay in DNS.
resource "aws_acm_certificate" "this" {
  count = length(var.domain_names) > 0 ? 1 : 0

  region                    = "us-east-1"
  domain_name               = var.domain_names[0]
  subject_alternative_names = slice(var.domain_names, 1, length(var.domain_names))
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Waits until ACM has issued the certificate, so the distribution never gets one that
# isn't valid yet. A separate switch, not part of domain_names: on a new certificate it
# would hold the apply until someone adds the validation records, which only the
# finished apply's outputs show.
resource "aws_acm_certificate_validation" "this" {
  count = var.serve_domain_names ? 1 : 0

  region          = "us-east-1"
  certificate_arn = aws_acm_certificate.this[0].arn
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
  comment = "index.html for directory paths, trailing-slash and www redirects"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/index-rewrite.js")
}

# AWS managed policy, looked up by name rather than by ID.
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

# The same security headers as AWS's Managed-SecurityHeadersPolicy, in a policy of our
# own: a distribution takes only one response headers policy, and a managed one can't
# have headers added to it. noindex adds X-Robots-Tag for copies that search engines
# should leave out.
resource "aws_cloudfront_response_headers_policy" "this" {
  name    = "${var.bucket_name}-headers"
  comment = var.noindex ? "Security headers, plus X-Robots-Tag: noindex, nofollow" : "Security headers"

  security_headers_config {
    content_type_options {
      override = true
    }

    frame_options {
      frame_option = "SAMEORIGIN"
      override     = false
    }

    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = false
    }

    strict_transport_security {
      access_control_max_age_sec = 31536000
      override                   = false
    }

    xss_protection {
      protection = true
      mode_block = true
      override   = false
    }
  }

  dynamic "custom_headers_config" {
    for_each = var.noindex ? [1] : []

    content {
      items {
        header   = "X-Robots-Tag"
        value    = "noindex, nofollow"
        override = true
      }
    }
  }
}

resource "aws_cloudfront_distribution" "this" {
  enabled             = true
  comment             = var.comment
  aliases             = var.serve_domain_names ? var.domain_names : []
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
    response_headers_policy_id = aws_cloudfront_response_headers_policy.this.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.index_rewrite.arn
    }
  }

  # A missing file comes back from S3 as 403 (see the bucket policy). Show it as a 404,
  # with the site's own page instead of S3's XML. CloudFront can only change the status
  # when it serves a page, so the bucket must hold /404.html. The page is served at
  # whatever URL was requested, so its links and assets need absolute paths.
  custom_error_response {
    error_code            = 403
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 60
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # The *.cloudfront.net domain keeps CloudFront's own certificate either way. SNI only:
  # a dedicated-IP certificate costs $600/month.
  viewer_certificate {
    cloudfront_default_certificate = !var.serve_domain_names
    acm_certificate_arn            = var.serve_domain_names ? aws_acm_certificate_validation.this[0].certificate_arn : null
    ssl_support_method             = var.serve_domain_names ? "sni-only" : null
    minimum_protocol_version       = var.serve_domain_names ? "TLSv1.2_2021" : null
  }
}
