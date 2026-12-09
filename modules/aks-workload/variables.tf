variable "name" {
  description = "Landing zone name from the request, for example lz-legacy-dev."
  type        = string
}

variable "base_name" {
  description = "Name stem from the landing-zone module, for example lzv-legacy-dev-plc."
  type        = string
}

variable "location" {
  description = "Region of the cluster."
  type        = string
}

variable "resource_group_name" {
  description = "Landing zone resource group that holds the cluster."
  type        = string
}

variable "tags" {
  description = "Tags for every resource; must include owner and costCenter."
  type        = map(string)
}

variable "subnet_ids" {
  description = "Subnets of the landing zone spoke: aks-nodes, ingress and private-endpoints."
  type = object({
    nodes             = string
    ingress           = string
    private_endpoints = string
  })
}

variable "private_dns_zone_ids" {
  description = "Central private DNS zone IDs by zone name (connectivity stack)."
  type        = map(string)
}

variable "pod_cidr" {
  description = "CNI Overlay pod range. Not routed outside the cluster, so every cluster can reuse it (ipam: aks-pods)."
  type        = string
}

variable "service_cidr" {
  description = "Kubernetes service range (ipam: aks-services)."
  type        = string
}

variable "node_count" {
  description = "Nodes in the single system pool (request: aks.nodeCount)."
  type        = number
}

variable "node_size" {
  description = "VM size of the nodes (request: aks.nodeSize)."
  type        = string
}

variable "max_pods" {
  description = "Pods per node. AKS reserves memory per possible pod, so a lower number leaves more memory for workloads on a small node."
  type        = number
  default     = 80
}

variable "installations" {
  description = "Customer installations on this cluster (request: aks.installations). Each gets a namespace, a workload identity and a Key Vault."
  type        = list(string)
}

variable "workload_service_account" {
  description = "Service account name the application chart uses in every installation namespace."
  type        = string
  default     = "legacy-app"
}

variable "owner_group_object_id" {
  description = "The team's Entra group: cluster access and secret management."
  type        = string
}

variable "deployment_identity" {
  description = "The team's deployment identity, given AcrPush for the image pipeline. 'enabled' must be known at plan time; the object ID usually isn't for a new landing zone."
  type = object({
    enabled      = bool
    principal_id = optional(string)
  })
  default = { enabled = false }
}

variable "container_registry" {
  description = "Shared registry from the shared-services stack."
  type = object({
    id           = string
    login_server = string
  })
}

variable "admin_ip_ranges" {
  description = "Public IP ranges (CIDR) allowed to reach the API server and the Key Vaults. Empty means no restriction on the API server and private endpoint only for the vaults."
  type        = list(string)
  default     = []
  sensitive   = true
}

variable "azure_policy_enabled" {
  description = "Azure Policy add-on, which evaluates the Kubernetes policies inside the cluster. It uses about 0.3 vCPU, so it can be switched off on a very small node."
  type        = bool
  default     = true
}

variable "gitops" {
  description = "Git repository Flux reconciles, and the folder for this cluster."
  type = object({
    url    = string
    branch = string
    path   = string
  })
}

variable "policies_enforced" {
  description = "Enforce the Kubernetes policies instead of only reporting (ADR-0012)."
  type        = bool
  default     = false
}

variable "database_enabled" {
  description = "One PostgreSQL Flexible Server per installation (request: aks.database = postgresql)."
  type        = bool
  default     = false
}

variable "database_sku" {
  description = "PostgreSQL compute size. Burstable B1ms in the demo; General Purpose in production."
  type        = string
  default     = "B_Standard_B1ms"
}
