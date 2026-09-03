# angelosathanasakis.com

[![deploy](https://github.com/daru87/angelosathanasakis.com/actions/workflows/deploy.yml/badge.svg)](https://github.com/daru87/angelosathanasakis.com/actions/workflows/deploy.yml)

Personal site and portfolio. Static, served from a private S3 origin behind CloudFront,
provisioned end to end with Terraform.

Deployed by GitHub Actions on every push to `main`, after a 16-check launch gate passes.
**There is no AWS access key in this repository or in GitHub.** Actions presents a
short-lived OIDC token and assumes a role whose trust policy is pinned to this repository
and to `main`; the role can list the origin bucket, write objects and invalidate one
CloudFront distribution, and nothing else. See `terraform/github-oidc.tf`.

The infrastructure is deliberately public: it is the same S3 + CloudFront + Terraform pattern
I ship for clients, so the site is its own smallest case study. Live at
**[angelosathanasakis.com](https://angelosathanasakis.com)**.

## Architecture

```
Cloudflare DNS (DNS-only, apex CNAME flattening, CAA)
   │
   ▼
CloudFront ──┬── ACM certificate (us-east-1, DNS-validated)
   │         ├── Response headers policy (HSTS, CSP, frame-deny)
   │         └── CloudFront Function (directory index rewrite, for /el/)
   │
   ▼  Origin Access Control (SigV4)
S3 bucket, private, versioned, SSE-S3, TLS-only bucket policy
```

**Design notes**

- The origin bucket has **no public access and no website hosting**. CloudFront reaches it
  via Origin Access Control, and the bucket policy is scoped to this distribution's ARN
  specifically, not to CloudFront in general.
- **DNS is at Cloudflare, not Route 53.** The domain is registered with Cloudflare Registrar,
  which requires the zone to stay on Cloudflare nameservers. Records are deliberately
  **DNS-only**: ACM validation fails through the proxy, and CloudFront already terminates TLS
  and handles caching, so proxying would stack two CDNs for no gain. Removing the Route 53
  hosted zone also removed the only fixed cost in the stack.
- **The Content Security Policy is `default-src 'none'`**, with `script-src 'self'` and
  `style-src 'self'` and no `unsafe-inline`. That means no inline `style=` attributes and no
  inline `<script>`, anywhere. Both render perfectly on localhost and are silently dropped in
  production, so `tools/check.ps1` fails the build on either. JSON-LD is exempt: it is a data
  block, never executed.
- **No WAF on v1.** A web ACL costs roughly $5/month, about five times everything else here,
  and protects a static page from very little. It goes in when the interactive Bedrock demo
  does, which is when there is something worth abusing.
- **AWS Budgets** alerts at 80% actual and 100% forecast. This account is past its free-tier
  window, so unmonitored spend is a real risk rather than a theoretical one.
- Noncurrent object versions expire after 30 days. Versioning is there for rollback, not for
  accumulating storage cost.
- `PriceClass_100` (US and EU edge locations). The audience is European.

## Bilingual by real URLs

English at `/`, Greek at `/el/`, with reciprocal `hreflang` and an `x-default`. No runtime
language toggle, because a toggle leaves one language unindexed and the whole point is to be
found. `tools/check.ps1` enforces page-for-page parity between the two trees.

Greek capitals carry no accent, and browsers are inconsistent about stripping the tonos
through `text-transform: uppercase` even with `lang="el"` set. Anything rendered in caps is
therefore already unaccented in the source, and there is a check for that too.

## Cost

| Item | Monthly |
|---|---|
| S3 storage and requests | ~$0.01 |
| CloudFront | Within the always-free 1 TB / 10M requests tier |
| ACM | Free |
| Cloudflare DNS | Free |
| **Total** | **~$0.01** |

Domain renewal is separate. Cloudflare Registrar charges at cost, roughly $10/year.

## Prerequisites

- Terraform >= 1.6
- AWS CLI v2, authenticated to a **personal** account
- Domain registered at Cloudflare, zone active

## Authentication

Never put credentials in this repo or in any file it tracks.

**AWS**, configure a named local profile and let Terraform read it:

```powershell
# Preferred, short-lived credentials via IAM Identity Center
aws configure sso --profile angelos-personal
aws sso login --profile angelos-personal

# Or an IAM user with MFA (not root)
aws configure --profile angelos-personal
```

**Cloudflare**, create a scoped API token (My Profile → API Tokens → Create Token →
Edit zone DNS), restricted to this zone only. Not the Global API Key. Pass it as an
environment variable so it can never be committed:

```powershell
$env:CLOUDFLARE_API_TOKEN = "..."
```

## First deploy

```powershell
cd terraform
cp terraform.tfvars.example terraform.tfvars   # then edit it
terraform init
terraform plan
terraform apply
```

Because DNS is already live at Cloudflare, the certificate validates within a minute or two.
No nameserver delegation step, no waiting on propagation. If `apply` sits on
`aws_acm_certificate_validation` for more than a few minutes, check that the validation CNAME
in the Cloudflare dashboard is **grey-clouded**; ACM cannot validate through the proxy.

Then publish the site:

```powershell
cd ..
./deploy.ps1 -Profile angelos-personal
```

## Publishing changes

```powershell
./tools/check.ps1 -Launch
./deploy.ps1
```

HTML is cached for 5 minutes, other assets for a year. The script invalidates `/*` on every
deploy, which is fine at this traffic level (1,000 free invalidation paths per month).

## `tools/check.ps1`

The launch gate, and the highest-value file in the repo. Every check exists because something
specific went wrong once, and the reason is written into the file next to it.

| Check | Catches |
|---|---|
| Broken references | A link or asset that resolves locally and 404s in production |
| Inline styles and scripts | Silently dropped by the CSP, invisible until it is live |
| Structured data | Invalid JSON-LD, or a placeholder inside it, which is a lie a machine will believe |
| Titles and metadata | A missing canonical or description |
| Images | A missing `width`, `height` or `alt` |
| Language parity | A page that exists in one tree and not the other |
| hreflang | A one-way or self-contradictory annotation |
| Greek capitals | An accented capital, which is wrong in Greek |
| Em dashes | A house style rule |
| Email addresses | A `mailto:` on a domain with no MX record |
| DMARC | A domain that publishes an address but no anti-spoofing policy |
| Download links | A PDF link without `download`, so the button opens instead of saving |
| Indexing state | `noindex` or a stale `robots.txt` surviving into a launch |

`-Launch` additionally fails while any placeholder or TODO note remains.

A check that cannot fail is worse than no check, because it reports success it did not earn.
Each one was verified against a deliberately broken page before being trusted.

## Security

The honest version first: this is a static site. No API, no database, no login,
no form, no server-side code. There is nothing to inject into, no session to steal
and no query to poison. Bots probing for `/wp-login.php`, `/.env` or `/.git/config`
get the styled 404 page, because CloudFront maps S3's 403 to 404 and the bucket
answers nothing but CloudFront anyway. Most of a web security checklist simply does
not apply here, and pretending otherwise would be theatre.

Two things do apply.

**Someone running up the bill.** The only attack with a real cost is looping requests
until CloudFront leaves the free tier. Three layers answer it: a $5 monthly budget at
80% actual and 100% forecast, Cost Anomaly Detection comparing each day against the
account's learned baseline, and an SNS topic so the anomaly alert arrives the day it
happens rather than in the next daily digest. Email subscribers cannot receive
`IMMEDIATE` notifications, which is the only reason the topic exists.

Rate limiting is deliberately absent. AWS WAF costs about $5/month, five times the
rest of the stack, to protect a page with nothing worth abusing. The cheaper answer,
when it is needed, is to flip the apex record to `proxied` and let Cloudflare's free
tier absorb it. That trades a second CDN hop for free rate limiting and bot filtering,
and it is the right trade the day the Bedrock demo ships and not before.

**Someone forging mail from the domain.** Publishing an address advertises a domain
worth spoofing. SPF alone does not stop it: SPF validates the envelope sender, which
the recipient never sees, while the `From:` line a human reads goes unchecked. So the
zone publishes DMARC at `p=reject` with strict alignment and `sp=reject` for
subdomains. Nothing legitimate sends as this domain, since Email Routing forwards and
cannot send, so there is no mail for enforcement to break. `tools/check.ps1` fails if
the record disappears and warns if it ever weakens to `p=none`.

Transport and browser-side hardening are in `cdn.tf`: HSTS with `preload` and a
two-year max-age, `default-src 'none'` CSP with no `unsafe-inline`, `frame-ancestors
'none'`, `base-uri 'none'`, `form-action 'none'`, `nosniff`, a restrictive
`Permissions-Policy`, and TLS 1.2 as the floor. The origin bucket blocks all public
access, enforces bucket-owner ownership, encrypts at rest, denies any request not
over TLS, and its policy names this one distribution's ARN rather than CloudFront in
general. CAA limits certificate issuance to the three CAs that legitimately issue for
this zone.

**The parts a repository cannot enforce**, which matter more than any of the above:
MFA on the root account, MFA on the IAM user, and not leaving a long-lived
`AdministratorAccess` access key sitting in `~/.aws/credentials`. Terraform can build
a locked-down bucket all day; none of it survives an account takeover.

## Email

`angelos@angelosathanasakis.com` runs on **Cloudflare Email Routing**, forwarding to a
personal mailbox. Free, and it writes its own MX, SPF and DKIM records into the zone.

**Terraform does not manage those records and must not.** It declares only the CNAME and CAA
records and never deletes what it did not create, so `apply` leaves the mail records alone.

Verified working: forwarded mail arrives with the envelope sender rewritten to this domain,
so SPF passes at the destination, and the original DKIM signature intact.

**Known limitation:** routing forwards, it does not send. Replies go out from the personal
address, not the domain. Closing that needs a real mailbox, which means Google Workspace at
roughly €6/month. Zoho's free tier cannot do it either, as it excludes IMAP, POP and SMTP.

## Roadmap

- [x] v1: static site, TLS, security headers, budget alerts
- [x] Case study pages with architecture diagrams, built in HTML and CSS rather than SVG so
      they reflow on a phone instead of shrinking to illegibility
- [x] Full Greek tree with reciprocal hreflang
- [ ] `og:image`, so a shared link renders a card instead of a bare URL
- [ ] Interactive RAG demo: Bedrock behind a Lambda Function URL, with hard token caps,
      per-IP rate limiting and a WAF in front. Cost containment is the design constraint,
      not the model.

## Licence

Published to be read, not to be reused. No licence is granted: the written content and the CV
are mine, and the AWS icon assets carry Amazon's own terms, which are reproduced verbatim in
`site/assets/img/aws/NOTICE.txt`. Borrow the ideas freely. If you want the Terraform, ask and
the answer is almost certainly yes.
