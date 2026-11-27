# ---------------------------------------------------------------------------
# Endpunkte & SANs
# ---------------------------------------------------------------------------

locals {
  cp_private_ips     = [for p in openstack_networking_port_v2.controlplane : p.all_fixed_ips[0]]
  worker_private_ips = [for p in openstack_networking_port_v2.worker : p.all_fixed_ips[0]]
  cp_floating_ips    = [for f in openstack_networking_floatingip_v2.controlplane : f.address]

  api_address_private = local.vip_mode ? openstack_networking_port_v2.vip[0].all_fixed_ips[0] : openstack_lb_loadbalancer_v2.api[0].vip_address
  api_address_public  = var.api_floating_ip ? openstack_networking_floatingip_v2.api[0].address : null
  api_host            = coalesce(var.api_dns_name, local.api_address_public, local.api_address_private)
  cluster_endpoint    = "https://${local.api_host}:6443"

  # Über welche Adresse erreicht Terraform die Talos-API eines Control-Plane-Nodes?
  #  1. eigene Floating IP des Nodes
  #  2. Octavia-FIP:50000 (apid leitet an den Ziel-Node weiter) – nur wenn die Config per user_data kommt,
  #     da Nodes im Maintenance-Mode nicht über den LB adressiert werden können
  #  3. private IP (self-hosted Runner / Bastion / VPN im Cluster-Netz)
  talos_via_lb = local.octavia_mode && var.api_floating_ip && var.config_via_user_data && !var.node_floating_ips
  cp_talos_endpoints = [
    for i in range(var.controlplane_count) :
    var.node_floating_ips ? local.cp_floating_ips[i] : (local.talos_via_lb ? local.api_address_public : local.cp_private_ips[i])
  ]
  worker_talos_endpoints = [
    for i in range(var.worker_count) :
    local.talos_via_lb ? local.api_address_public : local.worker_private_ips[i]
  ]
  talosconfig_endpoints = var.node_floating_ips ? local.cp_floating_ips : (local.talos_via_lb ? [local.api_address_public] : local.cp_private_ips)

  cert_sans = distinct(compact(concat(
    [local.api_address_private, local.api_address_public, var.api_dns_name],
    local.cp_floating_ips,
    var.extra_cert_sans,
  )))
}

# ---------------------------------------------------------------------------
# Config-Patches: generiert + aus dem Repo (patches/<rolle>/*.yaml)
# ---------------------------------------------------------------------------

locals {
  patch_dirs = compact(["${path.module}/patches", var.environment_patch_dir == null ? "" : "${path.root}/${var.environment_patch_dir}"])

  file_patches = {
    for role in ["common", "controlplane", "worker"] : role => flatten([
      for dir in local.patch_dirs : [
        for f in sort(fileset("${dir}/${role}", "*.yaml")) : file("${dir}/${role}/${f}")
      ]
    ])
  }

  generated_common_patch = yamlencode({
    machine = {
      install = {
        disk  = var.install_disk
        image = local.installer_image
      }
      certSANs = local.cert_sans
    }
  })

  generated_controlplane_patches = concat(
    [yamlencode({
      cluster = {
        apiServer = {
          certSANs = local.cert_sans
        }
      }
    })],
    local.vip_mode ? [yamlencode({
      apiVersion = "v1alpha1"
      kind       = "Layer2VIPConfig"
      name       = local.api_address_private
      link       = var.vip_link
    })] : []
  )

  controlplane_patches = concat([local.generated_common_patch], local.file_patches.common, local.generated_controlplane_patches, local.file_patches.controlplane)
  worker_patches       = concat([local.generated_common_patch], local.file_patches.common, local.file_patches.worker)
}

# ---------------------------------------------------------------------------
# Secrets & Machine-Configs
# ---------------------------------------------------------------------------

resource "talos_machine_secrets" "this" {
  talos_version = var.talos_version
}

data "talos_machine_configuration" "controlplane" {
  cluster_name       = var.cluster_name
  cluster_endpoint   = local.cluster_endpoint
  machine_type       = "controlplane"
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  talos_version      = var.talos_version
  kubernetes_version = var.kubernetes_version
  config_patches     = local.controlplane_patches
  docs               = false # hält die Config klein (user_data-Limit 64 KiB)
  examples           = false
}

data "talos_machine_configuration" "worker" {
  cluster_name       = var.cluster_name
  cluster_endpoint   = local.cluster_endpoint
  machine_type       = "worker"
  machine_secrets    = talos_machine_secrets.this.machine_secrets
  talos_version      = var.talos_version
  kubernetes_version = var.kubernetes_version
  config_patches     = local.worker_patches
  docs               = false
  examples           = false
}

data "talos_client_configuration" "this" {
  cluster_name         = var.cluster_name
  client_configuration = talos_machine_secrets.this.client_configuration
  endpoints            = local.talosconfig_endpoints
  nodes                = local.cp_private_ips
}

# ---------------------------------------------------------------------------
# Config anwenden (Erstkonfiguration im Maintenance-Mode bzw. Day-2-Änderungen)
# ---------------------------------------------------------------------------

resource "talos_machine_configuration_apply" "controlplane" {
  count = var.controlplane_count

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.controlplane.machine_configuration
  node                        = local.cp_private_ips[count.index]
  endpoint                    = local.cp_talos_endpoints[count.index]

  depends_on = [
    openstack_compute_instance_v2.controlplane,
    openstack_networking_floatingip_associate_v2.controlplane,
    openstack_networking_floatingip_associate_v2.api,
    openstack_lb_member_v2.api,
  ]
}

resource "talos_machine_configuration_apply" "worker" {
  count = var.worker_count

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.worker.machine_configuration
  node                        = local.worker_private_ips[count.index]
  endpoint                    = local.worker_talos_endpoints[count.index]

  depends_on = [
    openstack_compute_instance_v2.worker,
    talos_machine_bootstrap.this, # über den LB erreichbar erst, wenn die Control-Plane läuft
  ]
}

resource "talos_machine_bootstrap" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.cp_private_ips[0]
  endpoint             = local.cp_talos_endpoints[0]

  depends_on = [talos_machine_configuration_apply.controlplane]
}

resource "talos_cluster_kubeconfig" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.cp_private_ips[0]
  endpoint             = local.cp_talos_endpoints[0]

  depends_on = [talos_machine_bootstrap.this]
}
