# Azure deployment of the QB Interception Odds app ("Who throws a pick this weekend?").
#
#   Resource group
#   ├── Log Analytics workspace  ← where logs and telemetry are stored
#   ├── Application Insights     ← request/error monitoring for the web app
#   ├── App Service plan (Linux) ← the compute: F1 for dev, B1 for prod
#   ├── Linux Web App (Node 22)  ← runs app/server.js (deployed as a zip)
#   └── Storage account          ← general storage (e.g. future weekly stats snapshots)

locals {
  # e.g. "qbint-dev". Used in names so dev and prod never collide.
  name = "${var.project}-${var.environment}"

  tags = merge({
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
    course      = "cloud-final-project"
  }, var.tags)
}

# Several Azure names must be unique across ALL of Azure (web app, storage account),
# so a random 5-character suffix is added. It is stored in state, so it stays the
# same on every plan for a given workspace.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = local.tags

  lifecycle {
    # Safety check from the class guide: stops "prod.tfvars" from being applied
    # in the dev workspace (or the reverse) and overwriting the wrong environment.
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match. Run: terraform workspace select ${var.environment}"
    }
  }
}

# ---------- Monitoring ----------

resource "azurerm_log_analytics_workspace" "law" {
  name                = "log-${local.name}-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = local.tags
}

resource "azurerm_application_insights" "appi" {
  name                = "appi-${local.name}-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "Node.JS"
  tags                = local.tags
}

# ---------- Compute ----------

resource "azurerm_service_plan" "asp" {
  name                = "asp-${local.name}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  os_type             = "Linux"
  sku_name            = var.app_service_sku
  tags                = local.tags
}

resource "azurerm_linux_web_app" "app" {
  name                = "app-${local.name}-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  service_plan_id     = azurerm_service_plan.asp.id
  https_only          = true
  tags                = local.tags

  site_config {
    # Always On keeps the app warm, but the free F1 tier does not allow it.
    always_on           = var.app_service_sku != "F1"
    minimum_tls_version = "1.2"
    ftps_state          = "Disabled"

    application_stack {
      node_version = "22-lts"
    }

    # App Service runs "npm start" by default; set it explicitly to be clear.
    app_command_line = "node server.js"
  }

  app_settings = {
    # Read by server.js and shown in the page footer.
    ENVIRONMENT    = var.environment
    CLOUD_PROVIDER = "azure"

    # Sends request/exception telemetry to Application Insights.
    APPLICATIONINSIGHTS_CONNECTION_STRING = azurerm_application_insights.appi.connection_string

    # The app has no npm dependencies, so skip the Oryx build step on zip deploy.
    SCM_DO_BUILD_DURING_DEPLOYMENT = "false"
  }

  logs {
    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
  }
}

# ---------- Storage ----------

resource "azurerm_storage_account" "st" {
  # Storage names: 3-24 chars, lowercase letters and numbers only, globally unique.
  # "st" + "qbint" + "prod" + 5-char suffix = 16 chars.
  name                            = "st${var.project}${var.environment}${random_string.suffix.result}"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}
