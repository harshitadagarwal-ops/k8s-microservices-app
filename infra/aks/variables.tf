variable "subscription_id" {
  type    = string
  default = "fa278a85-3b0f-498c-9c49-80f32f3326aa"
}

variable "resource_group_name" {
  type    = string
  default = "rg-hackathon-Kube-pilot"
}

variable "cluster_name" {
  type    = string
  default = "dev-aks"
}

variable "kubernetes_version" {
  type    = string
  default = "1.32"
}

# Premium + AKSLongTermSupport is REQUIRED for 1.32 (and 1.31/1.33): in eastus2 those
# versions are LTS-only. The tier fee is ~$0.60/hr (~$438/mo), far more than the nodes.
# Versions >= 1.34 are on standard support and can use "Free" with "KubernetesOfficial".
variable "sku_tier" {
  type    = string
  default = "Free"

  validation {
    condition     = contains(["Free", "Standard", "Premium"], var.sku_tier)
    error_message = "sku_tier must be Free, Standard or Premium."
  }
}

variable "support_plan" {
  type    = string
  default = "KubernetesOfficial"

  validation {
    condition     = contains(["KubernetesOfficial", "AKSLongTermSupport"], var.support_plan)
    error_message = "support_plan must be KubernetesOfficial or AKSLongTermSupport."
  }
}

# DSv5 has 0 quota in this subscription/region; D2s_v3 is blocked. Standard_D2as_v7
# (2 vCPU / 8 GiB, AMD, x86) is the cheapest 8 GiB size available: ~$0.091/hr vs
# ~$0.132/hr for Standard_D2s_v7. The *l* sizes (D2als_v7, D2pls_v7) have only 4 GiB,
# too small for the Harness delegate (2 GiB request) plus AKS system pods.
variable "node_vm_size" {
  type    = string
  default = "Standard_D2as_v7"
}

# Cluster autoscaler: sits at node_min_count when idle, grows to node_max_count when
# pods are Pending. Quota: 10 vCPUs in the Dasv7 family (each node uses 2).
variable "enable_autoscaler" {
  type    = bool
  default = true
}

variable "node_min_count" {
  type    = number
  default = 1
}

variable "node_max_count" {
  type    = number
  default = 2
}

# Only used when enable_autoscaler = false.
variable "node_count" {
  type    = number
  default = 1
}

# Default is 128 GB Premium SSD per node. 64 GB is plenty for a dev cluster.
variable "os_disk_size_gb" {
  type    = number
  default = 64
}

variable "node_subnet_id" {
  type    = string
  default = null
}
