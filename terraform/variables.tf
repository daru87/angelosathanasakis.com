variable "aws_profile" {
  description = "Local AWS CLI profile to authenticate with. Never commit credentials."
  type        = string
}

variable "region" {
  description = "Primary region. Frankfurt is the sensible default for a Greek/EU audience."
  type        = string
  default     = "eu-central-1"
}

variable "project" {
  description = "Short project slug, used in resource names and tags."
  type        = string
  default     = "angelos-site"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "prod"
}

variable "owner" {
  description = "Tag value identifying the owner."
  type        = string
  default     = "angelos.athanasakis"
}

variable "repository" {
  description = "Source repository, for the Repository tag."
  type        = string
  default     = "github.com/<username>/angelosathanasakis.com"
}

variable "domain_name" {
  description = "Apex domain."
  type        = string
  default     = "angelosathanasakis.com"
}

variable "subject_alternative_names" {
  description = "Extra names on the certificate. www is served and redirected to apex."
  type        = list(string)
  default     = ["www.angelosathanasakis.com"]
}

variable "cloudflare_zone_id" {
  description = <<-EOT
    Cloudflare zone ID for domain_name. Find it on the zone's Overview page,
    bottom right under "Zone ID". Not a secret.
  EOT
  type        = string
}

variable "price_class" {
  description = "CloudFront price class. PriceClass_100 = US + EU, the cheapest option."
  type        = string
  default     = "PriceClass_100"
}

variable "prelaunch" {
  description = <<-EOT
    While true, CloudFront sends X-Robots-Tag: noindex, nofollow on every
    response. Pairs with Disallow: / in robots.txt and the meta tag in each
    page. A robots.txt only asks not to be crawled, so the header is what
    actually keeps the site out of search results.

    Set to false and re-apply at launch, then remove robots.txt and the meta
    tags. ./tools/check.ps1 -Launch verifies all three agree.
  EOT
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = <<-EOT
    Monthly cost alert threshold, in USD. AWS Budgets bills in the account's
    currency, not EUR. This is a personal credit card with no free tier, so the
    default is deliberately tight: anything above a few dollars means something
    is wrong, not that the site got popular.
  EOT
  type        = number
  default     = 5
}

variable "budget_alert_email" {
  description = "Address to notify when the budget threshold is forecast to be exceeded."
  type        = string
}
