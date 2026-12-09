variable "subscription_id" {
  description = "Subscription for shared services. In production this is a platform subscription; in the demo it is the single student subscription."
  type        = string
}

variable "location" {
  description = "Region of the shared services."
  type        = string
  default     = "polandcentral"
}

variable "prefix" {
  description = "Project prefix for every name."
  type        = string
  default     = "lzv"
}

variable "registry_sku" {
  description = "Container registry SKU. Basic in the demo; Premium in production for private endpoints, geo-replication and retention policies."
  type        = string
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.registry_sku)
    error_message = "registry_sku must be Basic, Standard or Premium."
  }
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}
