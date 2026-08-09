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
