terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.20"
    }
  }

  # Local state. Switch to an azurerm backend once a shared state storage account exists.
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id

  # Contributor on the resource group only; registering providers needs subscription scope.
  # Microsoft.ContainerService must be registered once by a subscription admin (done).
  resource_provider_registrations = "none"
}

# Existing resource group (not managed by this config).
data "azurerm_resource_group" "target" {
  name = var.resource_group_name
}

resource "azurerm_kubernetes_cluster" "dev" {
  name                = var.cluster_name
  location            = data.azurerm_resource_group.target.location
  resource_group_name = data.azurerm_resource_group.target.name
  dns_prefix          = var.cluster_name

  kubernetes_version = var.kubernetes_version
  sku_tier           = var.sku_tier
  support_plan       = var.support_plan

  automatic_upgrade_channel = "patch"

  # Cost: no Log Analytics / Container Insights (oms_agent) and no Defender are enabled.

  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_vm_size
    orchestrator_version        = var.kubernetes_version
    vnet_subnet_id              = var.node_subnet_id
    os_disk_size_gb             = var.os_disk_size_gb
    temporary_name_for_rotation = "systemtmp"

    auto_scaling_enabled = var.enable_autoscaler
    node_count           = var.enable_autoscaler ? null : var.node_count
    min_count            = var.enable_autoscaler ? var.node_min_count : null
    max_count            = var.enable_autoscaler ? var.node_max_count : null

    upgrade_settings {
      max_surge = "33%"
    }
  }

  # Remove idle extra nodes quickly (default is 10m).
  dynamic "auto_scaler_profile" {
    for_each = var.enable_autoscaler ? [1] : []
    content {
      scale_down_unneeded = "5m"
    }
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin = "azure"
    network_policy = "azure"
  }

  tags = {
    environment = "dev"
    owner       = "platform-team"
  }

  lifecycle {
    precondition {
      condition     = var.support_plan != "AKSLongTermSupport" || var.sku_tier == "Premium"
      error_message = "support_plan AKSLongTermSupport requires sku_tier = \"Premium\"."
    }
  }
}
