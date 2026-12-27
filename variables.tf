variable "yourname" {
  description = "Lowercase letters only, 9 characters or fewer."
  type        = string
  validation {
    condition     = can(regex("^[a-z]{1,9}$", var.yourname))
    error_message = "Use 1 to 9 lowercase letters."
  }
}

variable "location" {
  type    = string
  default = "eastus2"
}

# THE COST SWITCH: false = low-cost network only, true = firewall, Bastion and test VMs
variable "session_on" {
  type    = bool
  default = false
}

variable "vm_size" {
  type    = string
  default = "Standard_D2s_v6"
}

variable "vm_admin_password" {
  type      = string
  sensitive = true
}

variable "tags" {
  type = map(string)
  default = {
    project     = "hipaa-hub-spoke"
    environment = "lab"
    managed_by  = "terraform"
  }
}

# Hub: 10.0.0.0/16
variable "hub_address_space" {
  type    = string
  default = "10.0.0.0/16"
}
variable "hub_firewall_subnet" {
  type    = string
  default = "10.0.1.0/26"
}
variable "hub_bastion_subnet" {
  type    = string
  default = "10.0.2.0/26"
}
variable "hub_gateway_subnet" {
  type    = string
  default = "10.0.3.0/27"
}
variable "hub_shared_subnet" {
  type    = string
  default = "10.0.4.0/24"
}

# Spoke 1 (clinical): 10.1.0.0/16
variable "spoke1_address_space" {
  type    = string
  default = "10.1.0.0/16"
}
variable "spoke1_app_subnet" {
  type    = string
  default = "10.1.1.0/24"
}
variable "spoke1_data_subnet" {
  type    = string
  default = "10.1.2.0/24"
}

# Spoke 2 (analytics): 10.2.0.0/16
variable "spoke2_address_space" {
  type    = string
  default = "10.2.0.0/16"
}
variable "spoke2_app_subnet" {
  type    = string
  default = "10.2.1.0/24"
}
variable "spoke2_data_subnet" {
  type    = string
  default = "10.2.2.0/24"
}
