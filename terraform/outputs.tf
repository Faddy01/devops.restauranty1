output "resource_group_name" {
  value       = azurerm_resource_group.main.name
}

output "aks_cluster_name" {
  value       = azurerm_kubernetes_cluster.main.name
}

output "aks_cluster_host" {
  value       = azurerm_kubernetes_cluster.main.kube_config[0].host
  description = "API server endpoint"
  sensitive   = true
}

output "acr_login_server" {
  value       = azurerm_container_registry.acr.login_server
  description = "ACR login server URL (use as REGISTRY in CI/CD)"
}

output "acr_admin_username" {
  value       = azurerm_container_registry.acr.admin_username
  description = "ACR admin username"
  sensitive   = true
}

output "acr_admin_password" {
  value       = azurerm_container_registry.acr.admin_password
  description = "ACR admin password"
  sensitive   = true
}

output "kubeconfig_command" {
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.main.name} --name ${azurerm_kubernetes_cluster.main.name}"
  description = "Command to configure kubectl"
}
