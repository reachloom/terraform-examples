terraform {
  required_version = ">= 1.3"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

# The token comes from your environment: CLOUDFLARE_API_TOKEN.
provider "cloudflare" {}
