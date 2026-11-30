# dev-aks values. Everything else uses the defaults in variables.tf.

subscription_id     = "fa278a85-3b0f-498c-9c49-80f32f3326aa"
resource_group_name = "rg-hackathon-Kube-pilot"
cluster_name        = "dev-aks"

# Upgrade-test baseline. 1.32 is LTS-only in eastus2, so Premium + LTS is mandatory.
# Tier fee ~$0.60/hr (~$438/mo): STOP THE CLUSTER when not in use (see README).
kubernetes_version = "1.32"
sku_tier           = "Premium"
support_plan       = "AKSLongTermSupport"

# Cost: cheapest 8 GiB x86 size with quota, autoscaled 1..2 nodes, 64 GB OS disk.
node_vm_size      = "Standard_D2as_v7"
enable_autoscaler = true
node_min_count    = 1
node_max_count    = 2
os_disk_size_gb   = 64
