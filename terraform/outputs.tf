output "github_actions_role_arn" {
  description = <<-EOT
    Set this as the AWS_DEPLOY_ROLE_ARN repository VARIABLE in GitHub, under
    Settings > Secrets and variables > Actions > Variables. A variable rather
    than a secret because a role ARN is not a credential: it is useless without
    the OIDC trust policy, which is pinned to this repository and to main.
  EOT
  value       = aws_iam_role.github_actions.arn
}

output "certificate_status" {
  description = "Should read ISSUED once Cloudflare has served the validation records."
  value       = aws_acm_certificate.site.status
}

output "origin_bucket" {
  description = "S3 bucket to sync site files into."
  value       = aws_s3_bucket.site.id
}

output "distribution_id" {
  description = "CloudFront distribution ID, needed for cache invalidation."
  value       = aws_cloudfront_distribution.site.id
}

output "distribution_domain" {
  description = "CloudFront domain, useful for testing before DNS propagates."
  value       = aws_cloudfront_distribution.site.domain_name
}

output "site_url" {
  value = "https://${var.domain_name}"
}
