output "key_vault_name" {
  value = azurerm_key_vault.hub.name
}

output "log_analytics_workspace" {
  value = azurerm_log_analytics_workspace.hub.name
}

output "firewall_private_ip" {
  value = var.session_on ? azurerm_firewall.hub[0].ip_configuration[0].private_ip_address : "off"
}

output "cost_switch" {
  value = var.session_on ? "ON - billing hourly" : "OFF - low-cost mode"
}
