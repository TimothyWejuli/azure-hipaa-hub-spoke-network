# Everything here exists only while session_on = true

# ---------- Azure Firewall ----------
resource "azurerm_public_ip" "firewall" {
  count               = var.session_on ? 1 : 0
  name                = "pip-firewall-${var.yourname}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_firewall_policy" "hub" {
  count               = var.session_on ? 1 : 0
  name                = "fwpol-hipaa-${var.yourname}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_firewall_policy_rule_collection_group" "main" {
  count              = var.session_on ? 1 : 0
  name               = "rcg-hipaa"
  firewall_policy_id = azurerm_firewall_policy.hub[0].id
  priority           = 100

  network_rule_collection {
    name     = "deny-spoke-to-spoke"
    priority = 100
    action   = "Deny"
    rule {
      name                  = "deny-spoke1-to-spoke2"
      protocols             = ["Any"]
      source_addresses      = [var.spoke1_address_space]
      destination_addresses = [var.spoke2_address_space]
      destination_ports     = ["*"]
    }
    rule {
      name                  = "deny-spoke2-to-spoke1"
      protocols             = ["Any"]
      source_addresses      = [var.spoke2_address_space]
      destination_addresses = [var.spoke1_address_space]
      destination_ports     = ["*"]
    }
  }

  application_rule_collection {
    name     = "allow-approved-sites"
    priority = 200
    action   = "Allow"
    rule {
      name             = "allow-microsoft-packages"
      source_addresses = [var.spoke1_address_space, var.spoke2_address_space]
      destination_fqdns = [
        "packages.microsoft.com",
        "*.ods.opinsights.azure.com",
        "*.oms.opinsights.azure.com",
        "*.monitoring.azure.com"
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}

resource "azurerm_firewall" "hub" {
  count               = var.session_on ? 1 : 0
  name                = "fw-hipaa-${var.yourname}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.hub[0].id # connects the rules to the firewall
  depends_on          = [azurerm_firewall_policy_rule_collection_group.main]
  tags                = var.tags

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.hub_firewall.id
    public_ip_address_id = azurerm_public_ip.firewall[0].id
  }
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  count                          = var.session_on ? 1 : 0
  name                           = "diag-firewall"
  target_resource_id             = azurerm_firewall.hub[0].id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.hub.id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category = "AZFWNetworkRule"
  }
  enabled_log {
    category = "AZFWApplicationRule"
  }
}

# ---------- Routes: send spoke traffic to the firewall ----------
resource "azurerm_route_table" "spoke1" {
  count                         = var.session_on ? 1 : 0
  name                          = "rt-spoke1-${var.yourname}"
  location                      = azurerm_resource_group.spoke1.location
  resource_group_name           = azurerm_resource_group.spoke1.name
  bgp_route_propagation_enabled = false
  tags                          = var.tags

  route {
    name                   = "internet-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub[0].ip_configuration[0].private_ip_address
  }
  route {
    name                   = "spoke2-via-firewall"
    address_prefix         = var.spoke2_address_space
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub[0].ip_configuration[0].private_ip_address
  }
}

resource "azurerm_route_table" "spoke2" {
  count                         = var.session_on ? 1 : 0
  name                          = "rt-spoke2-${var.yourname}"
  location                      = azurerm_resource_group.spoke2.location
  resource_group_name           = azurerm_resource_group.spoke2.name
  bgp_route_propagation_enabled = false
  tags                          = var.tags

  route {
    name                   = "internet-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub[0].ip_configuration[0].private_ip_address
  }
  route {
    name                   = "spoke1-via-firewall"
    address_prefix         = var.spoke1_address_space
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub[0].ip_configuration[0].private_ip_address
  }
}

resource "azurerm_subnet_route_table_association" "spoke1_app" {
  count          = var.session_on ? 1 : 0
  subnet_id      = azurerm_subnet.spoke1_app.id
  route_table_id = azurerm_route_table.spoke1[0].id
}

resource "azurerm_subnet_route_table_association" "spoke1_data" {
  count          = var.session_on ? 1 : 0
  subnet_id      = azurerm_subnet.spoke1_data.id
  route_table_id = azurerm_route_table.spoke1[0].id
}

resource "azurerm_subnet_route_table_association" "spoke2_app" {
  count          = var.session_on ? 1 : 0
  subnet_id      = azurerm_subnet.spoke2_app.id
  route_table_id = azurerm_route_table.spoke2[0].id
}

resource "azurerm_subnet_route_table_association" "spoke2_data" {
  count          = var.session_on ? 1 : 0
  subnet_id      = azurerm_subnet.spoke2_data.id
  route_table_id = azurerm_route_table.spoke2[0].id
}

# ---------- Bastion: admin access with no public IP on the VMs ----------
resource "azurerm_public_ip" "bastion" {
  count               = var.session_on ? 1 : 0
  name                = "pip-bastion-${var.yourname}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "hub" {
  count               = var.session_on ? 1 : 0
  name                = "bastion-hipaa-${var.yourname}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  sku                 = "Basic"
  tags                = var.tags

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.hub_bastion.id
    public_ip_address_id = azurerm_public_ip.bastion[0].id
  }
}

# ---------- One small test VM per spoke, private IP only ----------
locals {
  test_vms = var.session_on ? {
    spoke1 = { rg = azurerm_resource_group.spoke1.name, subnet = azurerm_subnet.spoke1_app.id, ip = "10.1.1.10" }
    spoke2 = { rg = azurerm_resource_group.spoke2.name, subnet = azurerm_subnet.spoke2_app.id, ip = "10.2.1.10" }
  } : {}
}

resource "azurerm_network_interface" "test" {
  for_each            = local.test_vms
  name                = "nic-test-${each.key}"
  location            = var.location
  resource_group_name = each.value.rg
  tags                = var.tags

  accelerated_networking_enabled = true

  ip_configuration {
    name                          = "internal"
    subnet_id                     = each.value.subnet
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.ip
  }
}

resource "azurerm_linux_virtual_machine" "test" {
  for_each                        = local.test_vms
  name                            = "vm-test-${each.key}"
  location                        = var.location
  resource_group_name             = each.value.rg
  size                            = var.vm_size
  admin_username                  = "labadmin"
  admin_password                  = var.vm_admin_password
  disable_password_authentication = false
  network_interface_ids           = [azurerm_network_interface.test[each.key].id]
  tags                            = var.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}
