# Record every request made to Key Vault, allowed or refused
resource "azurerm_monitor_diagnostic_setting" "keyvault" {
  name                           = "diag-keyvault"
  target_resource_id             = azurerm_key_vault.hub.id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.hub.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "AuditEvent"
  }
}

# VNet flow logs for both spokes
locals {
  flow_log_vnets = {
    spoke1 = azurerm_virtual_network.spoke1.id
    spoke2 = azurerm_virtual_network.spoke2.id
  }
}

resource "azurerm_network_watcher_flow_log" "vnet" {
  for_each             = local.flow_log_vnets
  name                 = "flowlog-${each.key}-${var.yourname}"
  network_watcher_name = "NetworkWatcher_${var.location}"
  resource_group_name  = "NetworkWatcherRG"
  location             = var.location
  target_resource_id   = each.value
  storage_account_id   = azurerm_storage_account.audit.id
  enabled              = true
  version              = 2
  tags                 = var.tags

  retention_policy {
    enabled = true
    days    = 90
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = azurerm_log_analytics_workspace.hub.workspace_id
    workspace_region      = azurerm_log_analytics_workspace.hub.location
    workspace_resource_id = azurerm_log_analytics_workspace.hub.id
    interval_in_minutes   = 10
  }
}

# Optional, no charge: compliance scorecard. enforce = false keeps it report-only.
resource "azurerm_subscription_policy_assignment" "hipaa" {
  name                 = "hipaa-hitrust-lab"
  display_name         = "HITRUST/HIPAA (lab)"
  policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/a169a624-5599-4385-a696-c8d643089fab"
  subscription_id      = "/subscriptions/${data.azurerm_client_config.current.subscription_id}"
  location             = var.location
  enforce              = false

  identity {
    type = "SystemAssigned"
  }
}
