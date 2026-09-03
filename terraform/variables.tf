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
  default     = "github.com/daru87/angelosathanasakis.com"
}

variable "github_repository" {
  description = <<-EOT
    owner/repo, without the host. Pins the GitHub Actions OIDC trust policy in
    github-oidc.tf, so only workflows running on main in THIS repository can
    assume the deploy role. Getting this wrong is the difference between a
    scoped role and one any repository on GitHub could assume.
  EOT
  type        = string
  default     = "daru87/angelosathanasakis.com"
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

variable "anomaly_alert_usd" {
  description = <<-EOT
    Absolute daily cost impact, in USD, that triggers a Cost Anomaly Detection
    alert. This exists because a monthly budget is the wrong instrument for the
    only real attack on a static site: someone looping requests to run up the
    bill. A monthly threshold reports that yesterday was expensive. Anomaly
    detection reports it while it is still happening.
  EOT
  type        = number
  default     = 5
}

variable "anomaly_monitor_arn" {
  description = <<-EOT
    ARN of an existing Cost Explorer dimensional anomaly monitor to subscribe
    to. AWS allows only one per account and creates Default-Services-Monitor
    itself, so on an account that has already opened Cost Explorer this must
    point at that monitor. Leave empty to have Terraform create one.

    Find it with:
      aws ce get-anomaly-monitors --region us-east-1 \
        --query 'AnomalyMonitors[?MonitorDimension==`SERVICE`].MonitorArn'
  EOT
  type        = string
  default     = ""
}

variable "dmarc_policy" {
  description = <<-EOT
    DMARC policy for mail claiming to come from this domain. "reject" is correct
    here because no legitimate mail originates from it: Cloudflare Email Routing
    forwards inbound mail and cannot send, so replies leave from a personal
    mailbox under its own domain. Anything in the wild with this domain in the
    From: header is therefore forged, and receivers should drop it.

    Use "none" only to collect reports for a while before enforcing.
  EOT
  type        = string
  default     = "reject"

  validation {
    condition     = contains(["none", "quarantine", "reject"], var.dmarc_policy)
    error_message = "dmarc_policy must be one of: none, quarantine, reject."
  }
}

variable "dmarc_report_email" {
  description = <<-EOT
    Address for DMARC aggregate reports. Keeping it on this domain avoids the
    external-destination authorisation record a third-party address would need.
    Reports are daily XML from every large mail provider, so expect noise; the
    signal is a sudden report from a sender you do not recognise.
  EOT
  type        = string
  default     = "angelos@angelosathanasakis.com"
}
