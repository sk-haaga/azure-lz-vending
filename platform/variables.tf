variable "subscription_id" {
  description = "The demo subscription. It holds the platform resources and, in resource group mode, every landing zone."
  type        = string
}

variable "location" {
  description = "Default region for platform resources and policy managed identities."
  type        = string
  default     = "polandcentral"
}

variable "prefix" {
  description = "Project prefix. The management group IDs in lib/ are written with it, so change them there as well if you change it."
  type        = string
  default     = "lzv"

  validation {
    condition     = var.prefix == "lzv"
    error_message = "lib/architecture_definitions uses the prefix \"lzv\". Update the management group IDs there before changing the prefix."
  }
}

variable "allowed_locations" {
  description = "Regions where resources and resource groups may be created (Deny)."
  type        = list(string)
  default     = ["polandcentral"]

  validation {
    condition     = length(var.allowed_locations) > 0
    error_message = "Allow at least one region."
  }
}

variable "required_tags" {
  description = "Tags every project resource group must carry (Deny)."
  type        = list(string)
  default     = ["owner", "costCenter"]
}

variable "subscription_management_group" {
  description = "Management group for the demo subscription. With one subscription in resource group mode it sits under Landing zones."
  type        = string
  default     = "lzv-landingzones"
}

variable "log_retention_days" {
  description = "Log Analytics retention. 30 days is included in the ingestion price."
  type        = number
  default     = 30
}

variable "log_daily_quota_gb" {
  description = "Daily ingestion cap for Log Analytics, to protect the student credit. -1 means no cap."
  type        = number
  default     = 0.5
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}
