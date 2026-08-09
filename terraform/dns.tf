# DNS lives at Cloudflare, because Cloudflare Registrar requires the domain to
# use Cloudflare's authoritative nameservers. No Route 53 hosted zone, which
# also removes the only meaningful fixed cost in this stack.
#
# Every record here is DNS-only (proxied = false):
#   - ACM validation fails through the Cloudflare proxy.
#   - CloudFront already handles TLS, caching, compression and HSTS. Proxying
#     would stack two CDNs and two caches for no gain.
#
# Worth revisiting when the Bedrock demo ships: proxying the apex gives free
# rate limiting and DDoS protection, which is the cheapest answer to "someone
# is looping my LLM endpoint".

# ---------------------------------------------------------------------------
# ACM certificate validation
# ---------------------------------------------------------------------------

resource "cloudflare_dns_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.site.domain_validation_options : dvo.domain_name => {
      name    = dvo.resource_record_name
      content = dvo.resource_record_value
      type    = dvo.resource_record_type
    }
  }

  zone_id = var.cloudflare_zone_id
  name    = trimsuffix(each.value.name, ".")
  type    = each.value.type
  content = trimsuffix(each.value.content, ".")
  ttl     = 60
  proxied = false
  comment = "ACM validation, managed by Terraform"
}

# ---------------------------------------------------------------------------
# Site records
# ---------------------------------------------------------------------------

# Cloudflare flattens CNAMEs at the zone apex, so this resolves to A/AAAA
# records automatically. No ALIAS-type record needed.
resource "cloudflare_dns_record" "apex" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain_name
  type    = "CNAME"
  content = aws_cloudfront_distribution.site.domain_name
  ttl     = 1 # 1 = automatic
  proxied = false
  comment = "CloudFront distribution, managed by Terraform"
}

resource "cloudflare_dns_record" "www" {
  zone_id = var.cloudflare_zone_id
  name    = "www.${var.domain_name}"
  type    = "CNAME"
  content = aws_cloudfront_distribution.site.domain_name
  ttl     = 1
  proxied = false
  comment = "CloudFront distribution, managed by Terraform"
}

# ---------------------------------------------------------------------------
# DMARC
# ---------------------------------------------------------------------------

# Without this record, anyone can put angelos@angelosathanasakis.com in a From:
# header and most receivers will deliver it. SPF alone does not stop that: SPF
# validates the envelope sender, which the recipient never sees, and this zone
# publishes ~all rather than -all because Cloudflare Email Routing forwards.
#
# DMARC is what ties the visible From: domain to an authenticated identity and
# states what to do when they disagree. p=reject is safe here precisely because
# nothing legitimate sends as this domain, so there is no mail to break.
#
# Strict alignment on both, since there are no subdomains sending mail and no
# third-party sender to accommodate. sp=reject covers subdomains, which is the
# usual way a domain gets spoofed once the apex is locked down.
#
# Terraform owns this record but deliberately does not own the MX, SPF or DKIM
# records that Cloudflare Email Routing writes for itself. See the README.
resource "cloudflare_dns_record" "dmarc" {
  zone_id = var.cloudflare_zone_id
  name    = "_dmarc.${var.domain_name}"
  type    = "TXT"
  ttl     = 3600
  content = join(" ", [
    "v=DMARC1;",
    "p=${var.dmarc_policy};",
    "sp=${var.dmarc_policy};",
    "adkim=s;",
    "aspf=s;",
    "fo=1;",
    "rua=mailto:${var.dmarc_report_email};",
    "ruf=mailto:${var.dmarc_report_email}",
  ])
  comment = "DMARC, managed by Terraform"
}

# ---------------------------------------------------------------------------
# CAA
# ---------------------------------------------------------------------------

# Amazon issues the CloudFront certificate. Google Trust Services and Let's
# Encrypt are included because Cloudflare provisions Universal SSL for the zone
# regardless of proxy status. Locking CAA to amazon.com alone would block it
# and generate recurring failure notices.
resource "cloudflare_dns_record" "caa" {
  for_each = toset(["amazon.com", "pki.goog", "letsencrypt.org"])

  zone_id = var.cloudflare_zone_id
  name    = var.domain_name
  type    = "CAA"
  ttl     = 3600

  data = {
    flags = 0
    tag   = "issue"
    value = each.value
  }

  comment = "Managed by Terraform"
}
