variable "name" { type = string }
variable "resource_group" { type = string }
variable "location" { type = string }
variable "size" { type = string }
variable "public_ip" { type = bool }
variable "tags" { type = map(string) }

resource "azurerm_storage_account" "this" {
  name                            = var.name
  resource_group_name             = var.resource_group
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = replace(var.size, "Standard_", "")
  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
  public_network_access_enabled   = false
  tags                            = var.tags
}

output "id" { value = azurerm_storage_account.this.id }
