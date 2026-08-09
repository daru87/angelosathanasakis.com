<#
.SYNOPSIS
    Syncs ./site to the S3 origin bucket and invalidates the CloudFront cache.

.EXAMPLE
    ./deploy.ps1 -Profile angelos-personal
#>

[CmdletBinding()]
param(
    [string]$Profile = "angelos-personal",
    [string]$TerraformDir = "$PSScriptRoot/terraform",
    [string]$SiteDir = "$PSScriptRoot/site"
)

$ErrorActionPreference = "Stop"

Write-Host "Reading Terraform outputs..." -ForegroundColor Cyan
Push-Location $TerraformDir
try {
    $bucket         = terraform output -raw origin_bucket
    $distributionId = terraform output -raw distribution_id
} finally {
    Pop-Location
}

if (-not $bucket) { throw "Could not read origin_bucket from Terraform outputs. Has it been applied?" }

Write-Host "Bucket:       $bucket"
Write-Host "Distribution: $distributionId"

# HTML gets a short TTL so corrections go live quickly. Everything else is
# fingerprinted or static enough to cache hard.
Write-Host "`nSyncing assets (long cache)..." -ForegroundColor Cyan
aws s3 sync $SiteDir "s3://$bucket" `
    --profile $Profile `
    --delete `
    --exclude "*.html" `
    --cache-control "public, max-age=31536000, immutable"

Write-Host "`nSyncing HTML (short cache)..." -ForegroundColor Cyan
aws s3 sync $SiteDir "s3://$bucket" `
    --profile $Profile `
    --exclude "*" `
    --include "*.html" `
    --cache-control "public, max-age=300, must-revalidate" `
    --content-type "text/html; charset=utf-8"

Write-Host "`nInvalidating cache..." -ForegroundColor Cyan
$invalidation = aws cloudfront create-invalidation `
    --profile $Profile `
    --distribution-id $distributionId `
    --paths "/*" `
    --query "Invalidation.Id" `
    --output text

Write-Host "`nDone. Invalidation $invalidation in progress." -ForegroundColor Green
Write-Host "https://angelosathanasakis.com"
