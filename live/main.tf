# Live path: one real storage account per request, created by Terraform against the local
# Azure emulator (Floci AZ) on the self-hosted runner. Only requests/live/*.tfvars use this root.
# Moving to real Azure later = change only the provider block below (OIDC login, no metadata_host).
terraform {
  required_version = ">= 1.9.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
  backend "local" {} # state path is set per request file by scripts/live.ps1 (persists on the runner)
}

provider "azurerm" {
  features {
    storage {
      data_plane_available = false # emulator: no blob/queue hostnames to call
    }
  }
  use_cli         = false
  environment     = "stack"         # custom cloud described by metadata_host
  metadata_host   = "floci-az:4577" # the emulator, reached over the docker network "floci"
  subscription_id = "00000000-0000-0000-0000-000000000001"
  tenant_id       = "00000000-0000-0000-0000-000000000002"
  client_id       = "11111111-1111-1111-1111-111111111111" # emulator dev app, not a real identity
  client_secret   = "floci-az-dev-secret"                  # emulator dev secret, not a real secret
}

# Guardrails in Terraform itself: a live request can only ever be this one small resource.
variable "item" {
  type = string
  validation {
    condition     = var.item == "storage_account"
    error_message = "Live requests may only create a storage account."
  }
}
variable "size" {
  type = string
  validation {
    condition     = var.size == "Standard_LRS"
    error_message = "Live requests may only use Standard_LRS."
  }
}
variable "location" {
  type = string
  validation {
    condition     = var.location == "southeastasia"
    error_message = "Live requests may only use southeastasia."
  }
}
variable "resource_group" {
  type = string
  validation {
    condition     = var.resource_group == "rg-cloudreq-live"
    error_message = "Live requests may only use rg-cloudreq-live."
  }
}
variable "public_ip" {
  type = bool
  validation {
    condition     = !var.public_ip
    error_message = "Live requests may not be public."
  }
}
variable "name" { type = string }
variable "tags" { type = map(string) }

module "storage_account" {
  source         = "../terraform/modules/storage_account"
  name           = var.name
  resource_group = var.resource_group
  location       = var.location
  size           = var.size
  public_ip      = var.public_ip
  tags           = var.tags
}

# A private "logs" container in the account: the requester's "keep our log files", and what the
# emulator console shows (its Storage page lists the containers of one account).
resource "azurerm_storage_container" "logs" {
  name                  = "logs"
  storage_account_id    = module.storage_account.id # ARM API, no data-plane hostname needed
  container_access_type = "private"
}

output "resource_id" { value = module.storage_account.id }
output "container_id" { value = azurerm_storage_container.logs.id }
