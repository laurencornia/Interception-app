variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "qbint"
}

variable "environment" {
  description = "dev or prod. Must match the Terraform workspace."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "project_id" {
  description = "Existing GCP project ID. Use a separate project for dev and prod (see main.tf for why)."
  type        = string
}

variable "region" {
  description = "Region for the storage bucket, e.g. us-central1."
  type        = string
  default     = "us-central1"
}

variable "app_engine_location" {
  description = "App Engine location. Note: App Engine uses 'us-central' (no '1') for Iowa. Cannot be changed later."
  type        = string
  default     = "us-central"
}

variable "instance_class" {
  description = "App Engine Standard instance class. F1 is the smallest (free quota); F2 has twice the memory/CPU."
  type        = string
  default     = "F1"
}

variable "max_instances" {
  description = "Upper bound for automatic scaling. Keeps costs predictable."
  type        = number
  default     = 1
}
