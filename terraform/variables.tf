variable "item" {
  description = "Catalogue item: linux_vm, windows_vm or storage_account"
  type        = string
}

variable "name" {
  description = "Resource name chosen by the harness (naming convention enforced by policy)"
  type        = string
}

variable "resource_group" {
  type = string
}

variable "location" {
  type = string
}

variable "size" {
  type = string
}

variable "public_ip" {
  type    = bool
  default = false
}

variable "tags" {
  type = map(string)
}
