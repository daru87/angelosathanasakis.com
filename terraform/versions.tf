terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.60, < 7.0"
    }

    # v5 renamed cloudflare_record -> cloudflare_dns_record and changed `value`
    # to `content`. dns.tf uses the v5 schema. If `init` pulls v4, either bump
    # the constraint or rename the resources.
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }

  # Remote state. Chicken-and-egg: the bucket must exist before this works.
  # Create it once by hand (or apply locally first, then migrate), then uncomment.
  # Terraform >= 1.10 supports native S3 locking, so no DynamoDB table is needed.
  #
  # backend "s3" {
  #   bucket       = "angelos-tfstate-<accountid>"
  #   key          = "angelosathanasakis.com/terraform.tfstate"
  #   region       = "eu-central-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}
