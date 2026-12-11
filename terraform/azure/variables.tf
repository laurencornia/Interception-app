variable "project" {
  description = "Short project name used in every resource name. Lowercase letters and numbers only."
  type        = string
  default     = "qbint"

  validation {
    condition     = can(regex("^[a-z0-9]{3,10}$", var.project))
    error_message = "project must be 3-10 lowercase letters or numbers (it is used in the storage account name)."
  }
}

variable "environment" {
  description = "Deployment environment. Must match the Terraform workspace (dev or prod)."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "location" {
  description = "Azure region short name (e.g. eastus2). Azure for Students only allows a few regions per student: check Policy > Assignments > Allowed resource deployment regions."
  type        = string
}

variable "app_service_sku" {
  description = "App Service plan SKU. F1 is free (dev); B1 is the smallest paid tier (prod) and bills hourly against your credit."
  type        = string
  default     = "F1"
}

variable "log_retention_days" {
  description = "How long Log Analytics keeps logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Extra tags added to every resource."
  type        = map(string)
  default     = {}
}
