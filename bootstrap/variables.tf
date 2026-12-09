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

variable "github_owner_id" {
  description = "Numeric ID of the repository owner. Needed for GitHub's immutable OIDC subjects; leave null for repositories that still use name-only subjects."
  type        = string
  default     = null

  validation {
    condition     = var.github_owner_id == null || can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "github_owner_id must be the numeric owner ID, for example \"12345678\"."
  }
}

variable "github_repo_id" {
  description = "Numeric ID of the repository. Set together with github_owner_id."
  type        = string
  default     = null

  validation {
    condition     = (var.github_repo_id == null) == (var.github_owner_id == null)
    error_message = "Set both github_owner_id and github_repo_id, or neither."
  }

  validation {
    condition     = var.github_repo_id == null || can(regex("^[0-9]+$", var.github_repo_id))
    error_message = "github_repo_id must be the numeric repository ID."
  }
}

variable "tags" {
  description = "Extra tags merged into the default tags."
  type        = map(string)
  default     = {}
}
