provider "aws" {
  region  = var.region
  profile = var.aws_profile

  default_tags {
    tags = local.tags
  }
}

# CloudFront requires its ACM certificate in us-east-1, regardless of where
# everything else lives.
provider "aws" {
  alias   = "us_east_1"
  region  = "us-east-1"
  profile = var.aws_profile

  default_tags {
    tags = local.tags
  }
}

# Reads CLOUDFLARE_API_TOKEN from the environment. Do not put the token in a
# .tfvars file, because an env var can't be committed by accident.
provider "cloudflare" {}

locals {
  tags = {
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "terraform"
    Repository  = var.repository
    CostCenter  = "personal"
  }

  # Normalised name prefix for resources.
  name = "${var.project}-${var.environment}"
}
