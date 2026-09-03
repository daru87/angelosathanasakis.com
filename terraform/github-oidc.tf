# ---------------------------------------------------------------------------
# GitHub Actions deploys site/ to S3 and invalidates CloudFront.
#
# There is no access key anywhere in this. GitHub presents a short-lived OIDC
# token, AWS exchanges it for temporary credentials, and the trust policy below
# is the only thing deciding whether that exchange happens. Nothing to rotate,
# nothing to leak, and the repository is public.
#
# The account already has a gitlab.com provider for the client sites. AWS allows
# only ONE provider per issuer URL per account, so if a GitHub provider ever
# appears from another project, import it rather than declaring it twice:
#
#   terraform import aws_iam_openid_connect_provider.github \
#     arn:aws:iam::<account>:oidc-provider/token.actions.githubusercontent.com
# ---------------------------------------------------------------------------

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]

  # AWS validates GitHub's certificate chain against its own trust store and no
  # longer checks these values, but the field is still required. Both published
  # thumbprints are listed so a GitHub rotation cannot break an apply.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]

  tags = local.tags
}

locals {
  gh_owner = split("/", var.github_repository)[0]
  gh_repo  = split("/", var.github_repository)[1]
}

data "aws_iam_policy_document" "github_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # THE IMPORTANT BLOCK. Scoped to main on this one repository.
    #
    # Without the ref condition, any branch could assume this role, including a
    # branch pushed by a stranger opening a pull request from a fork. They would
    # then be able to overwrite the live site. The workflow also skips the deploy
    # job on pull_request events, but that is convention and this is enforcement.
    #
    # ⚠ GITHUB NOW ISSUES IMMUTABLE SUBJECT CLAIMS, and this cost a failed run.
    # The documented form everyone shows is:
    #
    #   repo:daru87/angelosathanasakis.com:ref:refs/heads/main
    #
    # What GitHub actually sent, read out of the token in a real run, was:
    #
    #   repo:daru87@149943799/angelosathanasakis.com@1328733141:ref:refs/heads/main
    #
    # The numeric owner and repository database IDs are appended, so that
    # renaming a repository cannot silently redirect trust to a different one.
    # StringEquals against the documented form fails with the unhelpful message
    # "Not authorized to perform sts:AssumeRoleWithWebIdentity".
    #
    # Both forms are matched below so this keeps working whichever GitHub sends.
    # Only the numeric IDs are wildcarded; the owner and repository names stay
    # pinned, and a GitHub username cannot contain '@', so "daru87@*" cannot be
    # spoofed by registering a lookalike account.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_repository}:ref:refs/heads/main",
        "repo:${local.gh_owner}@*/${local.gh_repo}@*:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name        = "${local.name}-github-actions"
  description = "Deploys site/ from GitHub Actions. Sync and invalidate only, no rights over infrastructure."

  assume_role_policy = data.aws_iam_policy_document.github_assume.json

  # A deploy takes well under a minute. An hour is the AWS floor.
  max_session_duration = 3600

  tags = local.tags
}

data "aws_iam_policy_document" "github_deploy" {
  # `aws s3 sync --delete` compares the local tree against the remote one before
  # deciding what to upload or remove, so listing is required and not optional.
  statement {
    sid       = "ListOriginBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.site.arn]
  }

  statement {
    sid    = "WriteObjects"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:GetObject",
    ]
    resources = ["${aws_s3_bucket.site.arn}/*"]
  }

  # Scoped to this distribution. CreateInvalidation cannot be narrowed below the
  # distribution ARN, so this is as tight as the API allows.
  statement {
    sid       = "InvalidateCache"
    effect    = "Allow"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = [aws_cloudfront_distribution.site.arn]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  name   = "deploy"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_deploy.json
}

# Deliberately NOT granted: any terraform, iam, acm, cloudfront-update or
# route53/cloudflare permission. The pipeline publishes content. Infrastructure
# changes stay a local `terraform apply` until the state moves to S3 (see the
# commented backend block in versions.tf).
