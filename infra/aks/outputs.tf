output "cluster_name" {
  value = azurerm_kubernetes_cluster.dev.name
}

output "cluster_id" {
  value = azurerm_kubernetes_cluster.dev.id
}

output "get_credentials_command" {
  value = "az aks get-credentials -g ${data.azurerm_resource_group.target.name} -n ${azurerm_kubernetes_cluster.dev.name}"
}
