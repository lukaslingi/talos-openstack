output "cluster_endpoint" {
  description = "Kubernetes-API-Endpunkt."
  value       = local.cluster_endpoint
}

output "cluster_info" {
  description = "Nicht-geheime Eckdaten des Clusters (landet unverschlüsselt in ansible/inventories/<env>/group_vars/all/cluster_info.yml)."
  value = {
    cluster_name       = var.cluster_name
    cluster_endpoint   = local.cluster_endpoint
    talos_version      = var.talos_version
    kubernetes_version = var.kubernetes_version
    schematic_id       = talos_image_factory_schematic.this.id
    installer_image    = local.installer_image
    image_id           = local.image_id
    api_endpoint_mode  = var.api_endpoint_mode
    controlplane_ips   = local.cp_private_ips
    worker_ips         = local.worker_private_ips
    talos_endpoints    = local.talosconfig_endpoints
  }
}

output "talosconfig" {
  description = "talosctl-Client-Konfiguration."
  value       = data.talos_client_configuration.this.talos_config
  sensitive   = true
}

output "kubeconfig" {
  description = "Admin-Kubeconfig."
  value       = talos_cluster_kubeconfig.this.kubeconfig_raw
  sensitive   = true
}

output "machine_secrets" {
  description = "Talos-Machine-Secrets (CAs, Tokens) im Format des Terraform-Providers – für Disaster Recovery."
  value       = yamlencode(talos_machine_secrets.this.machine_secrets)
  sensitive   = true
}

output "controlplane_machine_configuration" {
  description = "Gerenderte Machine-Config der Control-Plane-Nodes."
  value       = data.talos_machine_configuration.controlplane.machine_configuration
  sensitive   = true
}

output "worker_machine_configuration" {
  description = "Gerenderte Machine-Config der Worker-Nodes."
  value       = data.talos_machine_configuration.worker.machine_configuration
  sensitive   = true
}
