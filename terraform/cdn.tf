# ---------------------------------------------------------------------------
# Certificate (must live in us-east-1 for CloudFront)
# ---------------------------------------------------------------------------

resource "aws_acm_certificate" "site" {
  provider = aws.us_east_1

  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_acm_certificate_validation" "site" {
  provider = aws.us_east_1

  certificate_arn = aws_acm_certificate.site.arn

  # Taken from the certificate itself rather than from the Cloudflare resource,
  # so this doesn't depend on the provider's output attribute names. distinct()
  # because ACM can return the same validation record for apex and www.
  validation_record_fqdns = distinct([
    for dvo in aws_acm_certificate.site.domain_validation_options :
    trimsuffix(dvo.resource_record_name, ".")
  ])

  depends_on = [cloudflare_dns_record.cert_validation]
}

# ---------------------------------------------------------------------------
# Origin access
# ---------------------------------------------------------------------------

resource "aws_cloudfront_function" "rewrite" {
  name    = "${local.name}-directory-index"
  runtime = "cloudfront-js-2.0"
  comment = "Append index.html to directory-style requests (needed for /el/)"
  publish = true
  code    = file("${path.module}/functions/rewrite.js")
}

resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "${local.name}-oac"
  description                       = "OAC for ${var.domain_name} origin bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ---------------------------------------------------------------------------
# Security headers
# ---------------------------------------------------------------------------

resource "aws_cloudfront_response_headers_policy" "security" {
  name    = "${local.name}-security-headers"
  comment = "HSTS, CSP and hardening headers for ${var.domain_name}"

  security_headers_config {
    strict_transport_security {
      access_control_max_age_sec = 63072000
      include_subdomains         = true
      preload                    = true
      override                   = true
    }

    content_type_options {
      override = true
    }

    frame_options {
      frame_option = "DENY"
      override     = true
    }

    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }

    # default-src 'none' denies by default, so every resource type the page
    # actually uses has to be listed explicitly, including script-src, without
    # which the theme toggle and scroll behaviour would be blocked in
    # production while working fine locally.
    #
    # No 'unsafe-inline' anywhere: all CSS and JS is in external same-origin
    # files. When the Bedrock demo lands, connect-src gains its API origin and
    # nothing else needs to change.
    content_security_policy {
      content_security_policy = join("; ", [
        "default-src 'none'",
        "script-src 'self'",
        "style-src 'self'",
        "img-src 'self' data:",
        "font-src 'self'",
        "connect-src 'self'",
        "manifest-src 'self'",
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'",
        "upgrade-insecure-requests",
      ])
      override = true
    }
  }

  custom_headers_config {
    items {
      header   = "Permissions-Policy"
      value    = "camera=(), microphone=(), geolocation=(), payment=()"
      override = true
    }

    # Indexing state is a two-file ritual. robots.txt only asks not to be
    # *crawled*, and a page can still be *indexed* from an external link. The
    # header is what actually keeps it out of results while the site is being
    # written. Set prelaunch = false and re-apply to go public.
    dynamic "items" {
      for_each = var.prelaunch ? [1] : []
      content {
        header   = "X-Robots-Tag"
        value    = "noindex, nofollow"
        override = true
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Distribution
# ---------------------------------------------------------------------------

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = var.domain_name
  default_root_object = "index.html"
  price_class         = var.price_class
  aliases             = concat([var.domain_name], var.subject_alternative_names)

  origin {
    origin_id                = "s3-${aws_s3_bucket.site.id}"
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id       = "s3-${aws_s3_bucket.site.id}"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    # AWS managed policies: CachingOptimized + CORS-S3Origin.
    cache_policy_id            = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    origin_request_policy_id   = "88a5eaf4-2fd4-4709-b370-b4c650ea3fcf"
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.rewrite.arn
    }
  }

  # Single-page 404 handling. Returns the styled 404 rather than S3's XML error.
  custom_error_response {
    error_code            = 403
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 300
  }

  custom_error_response {
    error_code            = 404
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 300
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.site.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # Deliberately no WAF on v1. A web ACL costs ~$5/month, five times the rest
  # of this stack, and buys little for a static page. Add it when the Bedrock
  # demo goes live and there is actually something worth abusing.
}
