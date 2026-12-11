output "resource_group_name" {
  description = "Used by the az webapp deploy command."
  value       = azurerm_resource_group.rg.name
}

output "web_app_name" {
  description = "Used by the az webapp deploy command."
  value       = azurerm_linux_web_app.app.name
}

output "web_app_url" {
  description = "Open this in a browser after deploying the zip."
  value       = "https://${azurerm_linux_web_app.app.default_hostname}"
}

output "app_insights_name" {
  value = azurerm_application_insights.appi.name
}

output "storage_account_name" {
  value = azurerm_storage_account.st.name
}
