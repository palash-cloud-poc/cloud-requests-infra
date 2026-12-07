locals {
  create_vm      = var.item == "linux_vm" || var.item == "windows_vm"
  create_storage = var.item == "storage_account"
}

module "linux_vm" {
  source = "./modules/linux_vm"
  count  = var.item == "linux_vm" ? 1 : 0

  name           = var.name
  resource_group = var.resource_group
  location       = var.location
  size           = var.size
  public_ip      = var.public_ip
  tags           = var.tags
}

module "windows_vm" {
  source = "./modules/windows_vm"
  count  = var.item == "windows_vm" ? 1 : 0

  name           = var.name
  resource_group = var.resource_group
  location       = var.location
  size           = var.size
  public_ip      = var.public_ip
  tags           = var.tags
}

module "storage_account" {
  source = "./modules/storage_account"
  count  = var.item == "storage_account" ? 1 : 0

  name           = var.name
  resource_group = var.resource_group
  location       = var.location
  size           = var.size
  public_ip      = var.public_ip
  tags           = var.tags
}
