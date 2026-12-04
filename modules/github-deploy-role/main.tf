# An IAM role that one branch of one GitHub repository assumes from GitHub Actions,
# through the account's GitHub OIDC provider, to deploy static files into a bucket and
# invalidate the CloudFront distribution in front of it. No access keys: each workflow
# run gets credentials for an hour at most.
#
# Writes can be limited to a prefix (a demo app's own folder) and parts of the bucket
# can be denied (the demo folders, for the site's role). The deny is explicit, so no
# other statement can widen it.

locals {
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"

  write_resources = ["${local.bucket_arn}/${var.write_prefix}*"]
  deny_resources  = [for p in var.deny_prefixes : "${local.bucket_arn}/${p}"]
}

data "aws_iam_policy_document" "trust" {
  statement {
    sid     = "GitHubActionsBranch"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only workflow runs on this one branch: a pull request, another branch or a fork
    # gets a different subject and is refused.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.repository}:ref:refs/heads/${var.branch}"]
    }
  }
}

resource "aws_iam_role" "this" {
  name                 = var.name
  description          = "GitHub Actions deploys from ${var.repository} (${var.branch})"
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "deploy" {
  # aws s3 sync lists the destination to compare it with the local files.
  statement {
    sid       = "ListBucket"
    actions   = ["s3:ListBucket"]
    resources = [local.bucket_arn]

    dynamic "condition" {
      for_each = var.write_prefix == "" ? [] : [1]

      content {
        test     = "StringLike"
        variable = "s3:prefix"
        values   = ["${var.write_prefix}*"]
      }
    }
  }

  statement {
    sid = "WriteFiles"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
    ]
    resources = local.write_resources
  }

  dynamic "statement" {
    for_each = length(local.deny_resources) == 0 ? [] : [1]

    content {
      sid    = "KeepOutOfDeniedPrefixes"
      effect = "Deny"
      actions = [
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:AbortMultipartUpload",
      ]
      resources = local.deny_resources
    }
  }

  statement {
    sid = "InvalidateCache"
    actions = [
      "cloudfront:CreateInvalidation",
      "cloudfront:GetInvalidation",
    ]
    resources = [var.distribution_arn]
  }
}

resource "aws_iam_role_policy" "deploy" {
  name   = "deploy"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.deploy.json
}
