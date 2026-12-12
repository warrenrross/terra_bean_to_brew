# =============================================================================
# GCP VERSION: WRITTEN, NOT DEPLOYED
# This is the Google Cloud translation of the Azure Terraform in the repo root.
# It has been checked with `terraform validate` only. The course never provided
# GCP access, so it has never been planned or applied.
# =============================================================================

terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Credentials are NOT written here. Terraform uses Application Default
# Credentials (`gcloud auth application-default login`), so no secrets end up
# in Git. (Azure equivalent: ARM_SUBSCRIPTION_ID + az login.)
provider "google" {
  project = var.project_id
  region  = var.region
}
