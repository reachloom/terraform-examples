terraform {
  required_version = ">= 1.3"

  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

# Credentials come from your environment: AWS_PROFILE (or AWS access keys) and CLOUDFLARE_API_TOKEN.
provider "aws" {
  region = var.aws_region
}

provider "cloudflare" {}
