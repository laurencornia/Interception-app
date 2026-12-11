# Azure provider setup. Follows the class guide (terraform-azure-webapp-guide.md).
# The subscription ID is NOT stored in code. Export it before planning:
#   Bash:       export ARM_SUBSCRIPTION_ID=$(az account show --query id --output tsv)
#   PowerShell: $env:ARM_SUBSCRIPTION_ID = az account show --query id --output tsv

terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # State is kept locally (terraform.tfstate.d/<workspace>/). That is fine for a
  # class project; a team would use an "azurerm" backend in a storage account.
}

provider "azurerm" {
  features {
    resource_group {
      # Lets "terraform destroy" remove the group even if Azure added
      # helper resources inside it (e.g. smart detector alert rules).
      prevent_deletion_if_contains_resources = false
    }
  }
}
