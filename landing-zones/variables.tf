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

variable "admin_ip_ranges" {
  description = "Public IP ranges (CIDR) of the people who administer AKS migration landing zones: API server and Key Vault firewalls. Set from the LZV_ADMIN_IP_RANGES secret in the pipelines, for example [\"203.0.113.7/32\"]."
  type        = list(string)
  default     = []
  sensitive   = true

  validation {
    condition     = alltrue([for range in var.admin_ip_ranges : can(cidrhost(range, 0))])
    error_message = "Each admin IP range must be in CIDR form, for example 203.0.113.7/32."
  }
}

variable "aks_azure_policy_enabled" {
  description = "Azure Policy add-on on AKS migration clusters. Switch off only if a very small node runs out of CPU."
  type        = bool
  default     = true
}

variable "gitops_repository_url" {
  description = "Repository that Flux on each AKS migration cluster reconciles."
  type        = string
  default     = "https://github.com/sk-haaga/azure-lz-vending"
}

variable "gitops_branch" {
  description = "Branch that Flux follows."
  type        = string
  default     = "main"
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
