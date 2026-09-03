<#
    Launch gate for angelosathanasakis.com.

    Every check here exists because something specific goes wrong without it.
    The reason is written above each one, and that comment is what stops a future
    session deleting a check it doesn't understand.

    Usage:
        ./tools/check.ps1            # pre-launch: expects noindex to be present
        ./tools/check.ps1 -Launch    # launch gate: fails if noindex survives

    Exit code 1 if any check fails.
#>

[CmdletBinding()]
param(
    [switch]$Launch,
    # Forward slash, not backslash. PowerShell accepts '/' on Windows, but a
    # backslash is a legal filename character on Linux, so '..\site' resolves on
    # this laptop and throws on the GitHub Actions runner.
    [string]$SiteDir = (Join-Path $PSScriptRoot '../site')
)

$ErrorActionPreference = 'Stop'
$SiteDir = (Resolve-Path $SiteDir).Path
$fail = 0
$warn = 0

function Fail($msg) { Write-Host "  FAIL  $msg" -ForegroundColor Red;    $script:fail++ }
function Warn($msg) { Write-Host "  WARN  $msg" -ForegroundColor Yellow; $script:warn++ }
function Pass($msg) { Write-Host "  ok    $msg" -ForegroundColor DarkGray }
function Head($msg) { Write-Host "`n$msg" -ForegroundColor Cyan }

# Recursive, so the Greek tree under /el/ is checked too. Rel is added because
# index.html now exists twice and the bare filename would be ambiguous.
$pages = Get-ChildItem $SiteDir -Filter *.html -Recurse | ForEach-Object {
    $_ | Add-Member -NotePropertyName Rel `
                    -NotePropertyValue ($_.FullName.Substring($SiteDir.Length + 1) -replace '\\', '/') `
                    -PassThru
}
Write-Host "Checking $($pages.Count) pages in $SiteDir"

# ---------------------------------------------------------------------------
# Broken local references.
#
# A missing file never appears in a file listing, so this cannot be caught by
# looking at the directory. A preload for a deleted asset 404s in silence for
# weeks.
# ---------------------------------------------------------------------------
Head 'Local references'
$before = $fail
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    $refs = [regex]::Matches($html, '(?:href|src)="(/[^"#?]*)"') |
            ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
    foreach ($ref in $refs) {
        if ($ref -eq '/') { continue }
        $target = Join-Path $SiteDir ($ref.TrimStart('/') -replace '/', '\')
        if (-not (Test-Path $target)) { Fail "$($p.Rel) -> $ref does not exist" }
    }
}
if ($fail -eq $before) { Pass 'all local references resolve' }

# ---------------------------------------------------------------------------
# Inline style attributes and inline <style> blocks.
#
# The deployed CSP is style-src 'self' with no unsafe-inline. An inline style
# renders perfectly over http://localhost (no CSP) and is silently dropped in
# production. Worst failure mode there is, because it looks fine everywhere you test.
# ---------------------------------------------------------------------------
Head "Inline styles (CSP: style-src 'self')"
$inline = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    $n  = ([regex]::Matches($html, '\sstyle="')).Count
    $n += ([regex]::Matches($html, '<style[\s>]')).Count
    if ($n -gt 0) { Fail "$($p.Rel) has $n inline style(s)"; $inline += $n }
}
if ($inline -eq 0) { Pass 'no inline styles' }

# ---------------------------------------------------------------------------
# Inline event handlers and inline <script> blocks.
#
# Same reason: script-src 'self'. An onclick= attribute is dead in production.
#
# application/ld+json is excluded deliberately. It is a data block that the
# browser never executes, so CSP does not apply to it, and that is what makes
# structured data possible without loosening script-src.
# ---------------------------------------------------------------------------
Head "Inline scripts (CSP: script-src 'self')"
$js = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    $n  = ([regex]::Matches($html, '\son[a-z]+="')).Count
    $n += ([regex]::Matches($html, '<script(?![^>]*\ssrc=)(?![^>]*application/ld\+json)[^>]*>')).Count
    if ($n -gt 0) { Fail "$($p.Rel) has $n inline script(s)/handler(s)"; $js += $n }
}
if ($js -eq 0) { Pass 'no inline scripts or handlers' }

# ---------------------------------------------------------------------------
# Structured data must parse, and must not contain placeholders.
#
# "address": "TODO" is not an empty field to a machine, it is a claim, and it
# will be believed.
# ---------------------------------------------------------------------------
Head 'Structured data'
$before = $fail
$found = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    foreach ($m in [regex]::Matches($html, '(?s)<script type="application/ld\+json">(.*?)</script>')) {
        $found++
        $json = $m.Groups[1].Value
        try { $null = $json | ConvertFrom-Json }
        catch { Fail "$($p.Rel) has invalid JSON-LD: $($_.Exception.Message)" }
        if ($json -match 'TODO|PLACEHOLDER|xxx|example\.com') {
            Fail "$($p.Rel) has a placeholder inside JSON-LD"
        }
    }
}
if ($found -eq 0) { Warn 'no JSON-LD found on any page' }
elseif ($fail -eq $before) { Pass "$found JSON-LD block(s), valid and placeholder-free" }

# ---------------------------------------------------------------------------
# Titles.
#
# Over ~60 characters and Google truncates it in results.
# ---------------------------------------------------------------------------
Head 'Titles'
$before = $fail
$titles = 0
foreach ($p in $pages) {
    if ($p.Name -eq '404.html') { continue }
    $html  = Get-Content $p.FullName -Raw
    $title = [regex]::Match($html, '<title>(.*?)</title>').Groups[1].Value
    if (-not $title)            { Fail "$($p.Rel) has no <title>" }
    elseif ($title.Length -gt 60) { Warn "$($p.Rel) title is $($title.Length) chars: $title" }
    else { $titles++ }
}
# Report on success too. A section that prints nothing reads as a section that
# did not run, and that is how a check stops being trusted.
if ($fail -eq $before) { Pass "$titles title(s) present and within 60 characters" }

# ---------------------------------------------------------------------------
# Canonical and description.
# ---------------------------------------------------------------------------
Head 'Metadata'
$before = $fail
foreach ($p in $pages) {
    if ($p.Name -eq '404.html') { continue }
    $html = Get-Content $p.FullName -Raw
    if ($html -notmatch 'rel="canonical"')       { Fail "$($p.Rel) has no canonical" }
    if ($html -notmatch 'name="description"')    { Fail "$($p.Rel) has no meta description" }
}
if ($fail -eq $before) { Pass 'canonical and description present on every page' }

# ---------------------------------------------------------------------------
# Share cards.
#
# A page with og:title and og:description but no og:image previews as a grey
# text box everywhere it is shared, and LinkedIn caches that scrape. Adding the
# tag afterwards does not fix links already posted, so this has to be right
# before the URL is shared rather than after someone notices.
#
# The referenced file is checked on disk too. A broken og:image is worse than a
# missing one: the crawler follows the URL, gets a 404, and caches the failure.
#
# og:title and og:description are checked because they were missing from ten of
# the twelve pages and this section passed anyway. It only ever asserted the
# image, while the comment above it assumed the text tags were there. Scrapers do
# fall back to <title> and the meta description, so the previews were not broken,
# but a check that reports ok on a page it never looked at properly is worse than
# no check. Both tags are now required.
# ---------------------------------------------------------------------------
Head 'Share cards'
$before = $fail
$cards = 0
foreach ($p in $pages) {
    # 404 is deliberately excluded. Nobody shares a 404, and it carries no
    # canonical or description either.
    if ($p.Name -eq '404.html') { continue }
    $html = Get-Content $p.FullName -Raw

    foreach ($tag in 'og:title', 'og:description', 'og:image', 'og:image:width', 'og:image:height', 'og:image:alt') {
        if ($html -notmatch [regex]::Escape("property=`"$tag`"")) {
            Fail "$($p.Rel) has no $tag"
        }
    }
    if ($html -notmatch 'name="twitter:card"') { Fail "$($p.Rel) has no twitter:card" }

    $m = [regex]::Match($html, 'property="og:image" content="https://angelosathanasakis\.com(/[^"]+)"')
    if (-not $m.Success) {
        Fail "$($p.Rel) og:image is missing or not an absolute URL on this domain"
    } else {
        $cards++
        $file = Join-Path $SiteDir ($m.Groups[1].Value.TrimStart('/') -replace '/', '\')
        if (-not (Test-Path $file)) {
            Fail "$($p.Rel) og:image points at $($m.Groups[1].Value), which does not exist"
        }
    }
}
if ($fail -eq $before) { Pass "$cards page(s) with a share card, every file present" }

# ---------------------------------------------------------------------------
# Images must carry width and height.
#
# The attributes let the browser reserve space and avoid layout shift. They
# must be paired with height:auto in CSS or the image stretches. That pairing
# is already in styles.css.
# ---------------------------------------------------------------------------
Head 'Images'
$before = $fail
$imgs = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    foreach ($m in [regex]::Matches($html, '<img\b[^>]*>')) {
        $imgs++
        if ($m.Value -notmatch '\swidth=' -or $m.Value -notmatch '\sheight=') {
            Fail "$($p.Rel) has an <img> without width/height"
        }
        if ($m.Value -notmatch '\salt=') { Fail "$($p.Rel) has an <img> without alt" }
    }
}
if ($imgs -eq 0)         { Pass 'no <img> tags yet (placeholders still in use)' }
elseif ($fail -eq $before) { Pass "$imgs <img> tag(s), all with width, height and alt" }

# ---------------------------------------------------------------------------
# A button that says Download must download.
#
# Without the download attribute the browser renders the PDF inline, because
# S3 serves it as Content-Disposition: inline. The button then does something
# other than what its own label promises, on every page, in both languages.
# The attribute value also sets the saved filename, so it lands as a name that
# means something in a recruiter's downloads folder rather than as cv.pdf.
# ---------------------------------------------------------------------------
Head 'Download links'
$before = $fail
$dl = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    foreach ($m in [regex]::Matches($html, '<a\b[^>]*href="[^"]*\.pdf"[^>]*>')) {
        $dl++
        if ($m.Value -notmatch '\sdownload=') {
            Fail "$($p.Rel) links a PDF without a download attribute"
        }
    }
}
if ($dl -eq 0)             { Warn 'no PDF links found' }
elseif ($fail -eq $before) { Pass "$dl PDF link(s), all set to download rather than open" }

# ---------------------------------------------------------------------------
# Language parity.
#
# A page that exists in one tree and not the other is a dead language switch:
# the visitor clicks EL, gets a 404, and does not come back.
# ---------------------------------------------------------------------------
Head 'Language parity'
$before = $fail
$en = $pages | Where-Object { $_.Rel -notmatch '^el/' -and $_.Name -ne '404.html' } | ForEach-Object { $_.Rel }
$el = $pages | Where-Object { $_.Rel -match  '^el/' } | ForEach-Object { $_.Rel -replace '^el/', '' }

foreach ($f in $en) { if ($el -notcontains $f) { Fail "$f has no Greek counterpart at el/$f" } }
foreach ($f in $el) { if ($en -notcontains $f) { Fail "el/$f has no English counterpart at $f" } }
if ($fail -eq $before) { Pass "$($en.Count) pages present in both languages" }

# ---------------------------------------------------------------------------
# Reciprocal hreflang.
#
# Google needs both sides of the pair to point at each other, plus an
# x-default. A one-way annotation is ignored entirely.
# ---------------------------------------------------------------------------
Head 'hreflang'
$before = $fail
foreach ($p in $pages) {
    if ($p.Name -eq '404.html') { continue }
    $html = Get-Content $p.FullName -Raw
    foreach ($lang in 'en', 'el', 'x-default') {
        if ($html -notmatch "hreflang=`"$lang`"") { Fail "$($p.Rel) has no hreflang=`"$lang`"" }
    }
    $declared = [regex]::Match($html, '<html[^>]*\slang="([a-z-]+)"').Groups[1].Value
    $expected = if ($p.Rel -match '^el/') { 'el' } else { 'en' }
    if ($declared -ne $expected) { Fail "$($p.Rel) declares lang=`"$declared`", expected `"$expected`"" }
}
if ($fail -eq $before) { Pass 'reciprocal hreflang and correct lang attribute on every page' }

# ---------------------------------------------------------------------------
# Greek capitals carry no accent.
#
# ΚΟΥΡΕΙΟΝ, never ΚΟΥΡΕΊΟΝ. Browsers are inconsistent about stripping the tonos
# when uppercasing via CSS even with lang="el", so any text rendered through
# text-transform: uppercase must already be unaccented at source. The dialytika
# (Ϊ, Ϋ) is not an accent and stays.
# ---------------------------------------------------------------------------
Head 'Greek capitals'
$before = $fail
$upperClasses = 'eyebrow|meta-k|card-status|pk|chip|case-h4'
foreach ($p in $pages | Where-Object { $_.Rel -match '^el/' }) {
    $html = Get-Content $p.FullName -Raw
    $blocks  = [regex]::Matches($html, "<[^>]*class=`"[^`"]*\b($upperClasses)\b[^`"]*`"[^>]*>([^<]*)<")
    $blocks += [regex]::Matches($html, '<div class="cert-head"><h3>([^<]*)</h3>')
    foreach ($m in $blocks) {
        $text = $m.Groups[$m.Groups.Count - 1].Value
        if ($text -match '[άέήίόύώΆΈΉΊΌΎΏ]') {
            Fail "$($p.Rel) has an accent in uppercase-transformed text: $($text.Trim())"
        }
    }
}
if ($fail -eq $before) { Pass 'no tonos in uppercase-transformed Greek' }

# ---------------------------------------------------------------------------
# Every mailto: domain must actually accept mail.
#
# A published address with no MX record is a dead link that looks alive, which
# is worse than no address at all: the sender believes they have contacted you.
# It fails silently in both directions, so nothing surfaces it except a lookup.
#
# Network-dependent, so it degrades to a warning when DNS cannot be reached
# rather than failing a build for being offline.
# ---------------------------------------------------------------------------
Head 'Email addresses resolve'
$before = $fail
$domains = @{}
foreach ($p in $pages) {
    foreach ($m in [regex]::Matches((Get-Content $p.FullName -Raw), 'mailto:[^"''>\s]*@([^"''>\s?]+)')) {
        $domains[$m.Groups[1].Value.ToLower()] = $true
    }
}

if ($domains.Count -eq 0) { Warn 'no mailto: links found on any page' }

# Try the system resolver first, then public ones. Windows negatively caches a
# missing record, so immediately after creating MX records the local resolver
# keeps answering "none" for the length of the SOA minimum. Trusting it alone
# produces a confident, wrong failure.
function Get-MxRecords($name) {
    foreach ($server in @($null, '1.1.1.1', '8.8.8.8')) {
        try {
            $p = @{ Name = $name; Type = 'MX'; ErrorAction = 'Stop' }
            if ($server) { $p.Server = $server }
            $mx = @(Resolve-DnsName @p | Where-Object { $_.QueryType -eq 'MX' })
            if ($mx.Count -gt 0) { return $mx }
        } catch { }
    }
    return @()
}

foreach ($d in $domains.Keys) {
    $mx = Get-MxRecords $d
    if ($mx.Count -gt 0) {
        Pass "$d accepts mail ($($mx.Count) MX records)"
    } elseif (-not (Test-Connection 1.1.1.1 -Count 1 -Quiet -ErrorAction SilentlyContinue)) {
        Warn "offline, could not verify MX for $d"
    } else {
        Fail "$d has NO MX record: mail sent there is discarded"
    }
}

# ---------------------------------------------------------------------------
# DMARC on every domain the site publishes an address for.
#
# Publishing an address invites mail in. It also advertises a domain worth
# forging, and SPF alone does not stop that: SPF validates the envelope sender,
# which the recipient never sees, while the From: line the human reads is
# unchecked. DMARC is what binds them, and without the record a receiver has no
# instruction and delivers the forgery.
#
# p=none is treated as a warning rather than a pass. It is a valid staging step
# while reports are collected, but it enforces nothing, and a monitoring-only
# policy left in place for a year is the usual way this ends.
# ---------------------------------------------------------------------------
Head 'DMARC'
$before = $fail

function Get-TxtRecords($name) {
    foreach ($server in @($null, '1.1.1.1', '8.8.8.8')) {
        try {
            $p = @{ Name = $name; Type = 'TXT'; ErrorAction = 'Stop' }
            if ($server) { $p.Server = $server }
            $txt = @(Resolve-DnsName @p | Where-Object { $_.QueryType -eq 'TXT' })
            if ($txt.Count -gt 0) { return $txt }
        } catch { }
    }
    return @()
}

foreach ($d in $domains.Keys) {
    $records = Get-TxtRecords "_dmarc.$d"
    $dmarc   = $records | ForEach-Object { $_.Strings -join '' } | Where-Object { $_ -match '^v=DMARC1' }

    if (-not $dmarc) {
        if (Test-Connection 1.1.1.1 -Count 1 -Quiet -ErrorAction SilentlyContinue) {
            Fail "$d has no DMARC record: anyone can forge mail from this domain"
        } else {
            Warn "offline, could not verify DMARC for $d"
        }
        continue
    }

    $policy = [regex]::Match($dmarc, '\bp=(none|quarantine|reject)\b').Groups[1].Value
    if ($policy -eq 'reject')          { Pass "$d publishes DMARC p=reject" }
    elseif ($policy -eq 'quarantine')  { Pass "$d publishes DMARC p=quarantine" }
    elseif ($policy -eq 'none')        { Warn "$d publishes DMARC p=none, which enforces nothing" }
    else                               { Fail "$d has a DMARC record with no readable policy: $dmarc" }
}

# ---------------------------------------------------------------------------
# Em dashes.
#
# Heavy em dash use is a recognisable machine-writing tic, and readers who have
# noticed it discount the writing on sight. Every one was replaced with the
# punctuation its sentence actually wanted: a colon, a comma or a full stop.
# This check exists so they do not creep back in one edit at a time.
#
# En dashes are fine and deliberate: numeric ranges (400–500, 2007–2023).
# ---------------------------------------------------------------------------
Head 'Em dashes'
$before = $fail
foreach ($p in $pages) {
    $n = ([regex]::Matches((Get-Content $p.FullName -Raw), [char]0x2014)).Count
    if ($n -gt 0) { Fail "$($p.Rel) contains $n em dash(es)" }
}
if ($fail -eq $before) { Pass 'no em dashes in any page' }

# ---------------------------------------------------------------------------
# Draft artefacts. Warnings while building, failures at launch.
# ---------------------------------------------------------------------------
Head 'Draft artefacts'
$ph = 0; $todo = 0
foreach ($p in $pages) {
    $html = Get-Content $p.FullName -Raw
    $ph   += ([regex]::Matches($html, 'class="ph ')).Count
    $todo += ([regex]::Matches($html, 'class="todo"')).Count
}
if ($ph   -gt 0) { if ($Launch) { Fail "$ph asset placeholder(s) remain" }  else { Warn "$ph asset placeholder(s) remain" } }
if ($todo -gt 0) { if ($Launch) { Fail "$todo editorial TODO note(s) remain" } else { Warn "$todo editorial TODO note(s) remain" } }
if ($ph -eq 0 -and $todo -eq 0) { Pass 'no placeholders or TODO notes' }

# ---------------------------------------------------------------------------
# Indexing state, the two-file ritual.
#
# robots.txt only asks not to be crawled. A page can still be indexed via an
# external link, which is why the meta tag (and the X-Robots-Tag header set in
# cdn.tf) must agree with it. A forgotten noindex keeps a site out of search
# for months with no visible symptom, so the launch mode fails on it.
# ---------------------------------------------------------------------------
Head 'Indexing state'
$robots     = Join-Path $SiteDir 'robots.txt'
$disallowed = (Test-Path $robots) -and ((Get-Content $robots -Raw) -match '(?m)^\s*Disallow:\s*/\s*$')
$noindexed  = @($pages | Where-Object { (Get-Content $_.FullName -Raw) -match 'name="robots"[^>]*noindex' }).Count

if ($Launch) {
    if ($disallowed)              { Fail 'robots.txt still has Disallow: /' }
    if ($noindexed -gt 0)         { Fail "$noindexed page(s) still carry meta noindex" }
    Write-Host "  note  also set prelaunch = false in terraform.tfvars and re-apply" -ForegroundColor Yellow
    if (-not $disallowed -and $noindexed -eq 0) { Pass 'site is indexable' }
} else {
    if (-not $disallowed)         { Warn 'robots.txt does NOT disallow crawling' }
    if ($noindexed -ne $pages.Count) { Warn "only $noindexed/$($pages.Count) pages carry meta noindex" }
    if ($disallowed -and $noindexed -eq $pages.Count) { Pass 'pre-launch: crawling blocked and every page noindexed' }
}

# ---------------------------------------------------------------------------
Write-Host ""
if ($fail -gt 0) {
    Write-Host "$fail failure(s), $warn warning(s)" -ForegroundColor Red
    exit 1
}
Write-Host "passed with $warn warning(s)" -ForegroundColor Green
