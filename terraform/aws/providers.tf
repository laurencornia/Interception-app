# AWS provider setup. WRITTEN, NOT DEPLOYED (per assignment).
# Credentials come from the AWS CLI profile or environment, never from code:
#   aws configure        (or export AWS_PROFILE=...)

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    # Zips the app/ folder during plan, so there is no separate build step.
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.region

  # Applied to every resource that supports tags (the AWS equivalent of
  # repeating "tags = local.tags" on every Azure resource).
  default_tags {
    tags = {
      project     = var.project
      environment = var.environment
      managed_by  = "terraform"
      course      = "cloud-final-project"
    }
  }
}
