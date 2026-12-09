variable "subscription_id" {
  description = "Subscription that holds the state storage and the pipeline identities."
  type        = string
}

variable "location" {
  description = "Azure region for bootstrap resources."
  type        = string
  default     = "polandcentral"
}

variable "prefix" {
  description = "Short prefix for every name this project creates. Keeps resources easy to find and remove in a shared tenant."
  type        = string
  default     = "lzv"

  validation {
    condition     = can(regex("^[a-z0-9]{2,8}$", var.prefix))
    error_message = "prefix must be 2-8 lowercase letters or digits."
  }
}

variable "github_owner" {
  description = "GitHub user or organisation that owns the repository."
  type        = string
  default     = "sk-haaga"
}

variable "github_repo" {
  description = "GitHub repository name."
  type        = string
  default     = "azure-lz-vending"
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}
