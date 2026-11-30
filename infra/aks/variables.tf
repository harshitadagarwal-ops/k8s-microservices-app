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
  default = "1.35"
}

# DSv5 has 0 quota in this subscription/region; Dsv7 has 10 vCPUs.
variable "node_vm_size" {
  type    = string
  default = "Standard_D2s_v7"
}

variable "node_count" {
  type    = number
  default = 2
}

variable "node_subnet_id" {
  type    = string
  default = null
}
