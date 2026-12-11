# Google Cloud provider setup. WRITTEN, NOT DEPLOYED (per assignment).
# Credentials come from the gcloud CLI, never from code:
#   gcloud auth application-default login

terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 8.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # GCP calls tags "labels". Applied to every resource that supports them.
  default_labels = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}
