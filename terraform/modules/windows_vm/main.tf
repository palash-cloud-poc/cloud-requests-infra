variable "name" { type = string }
variable "resource_group" { type = string }
variable "location" { type = string }
variable "size" { type = string }
variable "public_ip" { type = bool }
variable "tags" { type = map(string) }

resource "azurerm_network_interface" "this" {
  name                = "${var.name}-nic"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.resource_group
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = var.public_ip ? "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/publicIPAddresses/example" : null
  }
}

resource "azurerm_windows_virtual_machine" "this" {
  name                  = var.name
  location              = var.location
  resource_group_name   = var.resource_group
  size                  = var.size
  admin_username        = "azureuser"
  admin_password        = "ChangeMe-NotASecret" # replaced by the platform team's Key Vault flow
  network_interface_ids = [azurerm_network_interface.this.id]
  tags                  = var.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-g2"
    version   = "latest"
  }
}
