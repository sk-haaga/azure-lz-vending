variable "subscription_id" {
  description = "Subscription for the hub. In production this is the Connectivity subscription; in the demo it is the single student subscription."
  type        = string
}

variable "location" {
  description = "Region of the hub."
  type        = string
  default     = "polandcentral"
}

variable "prefix" {
  description = "Project prefix for every name."
  type        = string
  default     = "lzv"
}

variable "enable_firewall" {
  description = "Deploy Azure Firewall Basic in the hub and send spoke traffic through it. Costs roughly 0.40 EUR an hour plus data, so it is off by default."
  type        = bool
  default     = false
}

variable "enable_dns_resolver" {
  description = "Deploy DNS Private Resolver with an inbound endpoint that spokes and on-premises use as their DNS server. Costs roughly 0.20 EUR an hour per endpoint, so it is off by default; without it, landing zones link the central zones to their own spokes."
  type        = bool
  default     = false
}

variable "private_dns_zones" {
  description = "Central private DNS zones for private endpoints. Teams never create their own."
  type        = list(string)
  default = [
    "privatelink.blob.core.windows.net",
    "privatelink.vaultcore.azure.net",
    "privatelink.azurecr.io",
    "privatelink.postgres.database.azure.com",
  ]
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}
