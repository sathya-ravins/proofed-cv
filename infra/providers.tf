terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
  # Remote state (S3 + native locking) is switched on once the AWS account exists:
  # backend "s3" { bucket = "...", key = "proofed-cv/terraform.tfstate", region = "eu-west-2", use_lockfile = true }
}

locals {
  default_tags = {
    project     = var.project
    environment = var.environment
    owner       = "sathya-ravins"
    managed-by  = "terraform"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = local.default_tags
  }
}

# CloudFront only accepts ACM certificates issued in us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = local.default_tags
  }
}
