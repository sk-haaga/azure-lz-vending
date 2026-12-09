variable "request_file" {
  description = "Path to the request YAML, for example ../requests/lz-orders-dev.yaml."
  type        = string
}

variable "subscription_id" {
  description = "Demo subscription. In resource group mode every landing zone lives here."
  type        = string
}

variable "prefix" {
  description = "Project prefix for every name."
  type        = string
  default     = "lzv"
}

variable "budgets_enabled" {
  description = "Create a budget per landing zone."
  type        = bool
  default     = true
}

variable "type_policies_enforced" {
  description = "Enforce the type-specific policies instead of only reporting (ADR-0012)."
  type        = bool
  default     = false
}

variable "state" {
  description = "Where the platform state lives, to read the connectivity outputs (read-only)."
  type = object({
    subscription_id      = string
    resource_group_name  = string
    storage_account_name = string
    container_name       = string
  })
  default = {
    subscription_id      = "fe1b0865-4a66-4624-8e1b-d55e2893826d"
    resource_group_name  = "rg-lzv-tfstate-plc"
    storage_account_name = "stlzvtfstateqzlgf"
    container_name       = "tfstate"
  }
}
