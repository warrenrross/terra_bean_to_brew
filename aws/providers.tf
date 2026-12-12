# =============================================================================
# AWS VERSION: WRITTEN, NOT DEPLOYED
# This is the AWS translation of the Azure Terraform in the repo root. It has
# been checked with `terraform validate` only. The course never provided AWS
# access, so it has never been planned or applied.
# =============================================================================

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Credentials are NOT written here. Terraform reads them from the standard AWS
# environment variables or a profile (AWS_PROFILE, AWS_ACCESS_KEY_ID, ...),
# so no secrets end up in Git. (Azure equivalent: ARM_SUBSCRIPTION_ID.)
provider "aws" {
  region = var.region

  # Every resource gets these tags automatically (Azure equivalent: tags = local.tags).
  default_tags {
    tags = {
      project     = var.project
      environment = var.environment
      managed_by  = "terraform"
    }
  }
}
