variable "name" {
  description = "Landing zone name from the request, for example lz-orders-dev."
  type        = string
}

variable "type" {
  description = "Landing zone type: corp, online, aks-migration or sandbox."
  type        = string

  validation {
    condition     = contains(["corp", "online", "aks-migration", "sandbox"], var.type)
    error_message = "type must be corp, online, aks-migration or sandbox."
  }
}

variable "location" {
  description = "Region of the landing zone."
  type        = string
}

variable "location_short" {
  description = "Short region code used in names, for example plc."
  type        = string
}

variable "prefix" {
  description = "Project prefix for every name."
  type        = string
  default     = "lzv"
}

variable "subscription_id" {
  description = "Subscription that holds the landing zone. In resource group mode, the shared demo subscription."
  type        = string
}

variable "cidr" {
  description = "Spoke address range allocated by tools/ipam.py."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr, 0))
    error_message = "No valid IP range: allocate one with tools/ipam.py before planning."
  }
}

variable "tags" {
  description = "Tags for every resource; must include owner and costCenter."
  type        = map(string)
}

variable "owner_group_object_id" {
  description = "Entra group that gets Contributor on the landing zone."
  type        = string
}

variable "owner_email" {
  description = "Receives budget alerts."
  type        = string
}

variable "budget" {
  description = "Monthly budget amount, in the billing currency, and the month it starts."
  type = object({
    enabled = bool
    amount  = number
    start   = string # YYYY-MM-DD; the budget starts on the first day of that month
  })
}

variable "github_subject" {
  description = "OIDC subject of the team's GitHub workflow. When set, the landing zone gets a deployment identity that trusts it."
  type        = string
  default     = null
}

variable "hub" {
  description = "Outputs of the connectivity stack."
  type = object({
    resource_group_name  = string
    virtual_network_id   = string
    private_dns_zone_ids = map(string)
    dns_servers          = list(string)
    firewall_private_ip  = optional(string)
  })
}

variable "type_policies_enforced" {
  description = "Enforce the type-specific policies (Deny) instead of only reporting. Starts false (ADR-0012)."
  type        = bool
  default     = false
}
