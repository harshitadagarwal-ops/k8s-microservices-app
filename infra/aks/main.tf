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
  # Microsoft.ContainerService must be registered once by a subscription admin.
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
  sku_tier           = "Free"

  automatic_upgrade_channel = "patch"

  default_node_pool {
    name                 = "system"
    vm_size              = var.node_vm_size
    node_count           = var.node_count
    orchestrator_version = var.kubernetes_version
    vnet_subnet_id       = var.node_subnet_id

    upgrade_settings {
      max_surge = "33%"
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
}
