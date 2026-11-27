data "openstack_networking_network_v2" "external" {
  count    = var.external_network_name != null ? 1 : 0
  name     = var.external_network_name
  external = true
}

resource "openstack_networking_network_v2" "this" {
  count          = var.create_network ? 1 : 0
  name           = "${var.cluster_name}-net"
  admin_state_up = true
}

resource "openstack_networking_subnet_v2" "this" {
  count           = var.create_network ? 1 : 0
  name            = "${var.cluster_name}-subnet"
  network_id      = openstack_networking_network_v2.this[0].id
  cidr            = var.network_cidr
  ip_version      = 4
  dns_nameservers = var.dns_nameservers
}

resource "openstack_networking_router_v2" "this" {
  count               = var.create_network && var.external_network_name != null ? 1 : 0
  name                = "${var.cluster_name}-router"
  external_network_id = data.openstack_networking_network_v2.external[0].id
}

resource "openstack_networking_router_interface_v2" "this" {
  count     = length(openstack_networking_router_v2.this)
  router_id = openstack_networking_router_v2.this[0].id
  subnet_id = openstack_networking_subnet_v2.this[0].id
}

data "openstack_networking_subnet_v2" "existing" {
  count     = var.create_network ? 0 : 1
  subnet_id = var.existing_subnet_id
}

locals {
  network_id  = var.create_network ? openstack_networking_network_v2.this[0].id : var.existing_network_id
  subnet_id   = var.create_network ? openstack_networking_subnet_v2.this[0].id : var.existing_subnet_id
  subnet_cidr = var.create_network ? openstack_networking_subnet_v2.this[0].cidr : data.openstack_networking_subnet_v2.existing[0].cidr
}

# ---------------------------------------------------------------------------
# Ports (vor den Instanzen, damit die IPs für Zertifikate/Configs feststehen)
# ---------------------------------------------------------------------------

# Reservierter Port für die Talos-VIP (nur api_endpoint_mode = vip)
resource "openstack_networking_port_v2" "vip" {
  count              = local.vip_mode ? 1 : 0
  name               = "${var.cluster_name}-api-vip"
  network_id         = local.network_id
  security_group_ids = [openstack_networking_secgroup_v2.cluster.id]

  fixed_ip {
    subnet_id = local.subnet_id
  }
}

resource "openstack_networking_port_v2" "controlplane" {
  count              = var.controlplane_count
  name               = "${var.cluster_name}-cp-${count.index + 1}"
  network_id         = local.network_id
  security_group_ids = [openstack_networking_secgroup_v2.cluster.id]

  fixed_ip {
    subnet_id = local.subnet_id
  }

  # Neutron-Port-Security lässt die VIP sonst nicht durch
  dynamic "allowed_address_pairs" {
    for_each = local.vip_mode ? [1] : []
    content {
      ip_address = openstack_networking_port_v2.vip[0].all_fixed_ips[0]
    }
  }
}

resource "openstack_networking_port_v2" "worker" {
  count              = var.worker_count
  name               = "${var.cluster_name}-worker-${count.index + 1}"
  network_id         = local.network_id
  security_group_ids = [openstack_networking_secgroup_v2.cluster.id]

  fixed_ip {
    subnet_id = local.subnet_id
  }
}

# ---------------------------------------------------------------------------
# Floating IPs
# ---------------------------------------------------------------------------

resource "openstack_networking_floatingip_v2" "api" {
  count       = var.api_floating_ip ? 1 : 0
  pool        = var.external_network_name
  description = "${var.cluster_name} Kubernetes API"

  lifecycle {
    precondition {
      condition     = var.external_network_name != null
      error_message = "api_floating_ip = true benötigt external_network_name."
    }
  }
}

resource "openstack_networking_floatingip_associate_v2" "api" {
  count       = var.api_floating_ip ? 1 : 0
  floating_ip = openstack_networking_floatingip_v2.api[0].address
  port_id     = local.vip_mode ? openstack_networking_port_v2.vip[0].id : openstack_lb_loadbalancer_v2.api[0].vip_port_id

  depends_on = [openstack_networking_router_interface_v2.this]
}

resource "openstack_networking_floatingip_v2" "controlplane" {
  count       = var.node_floating_ips ? var.controlplane_count : 0
  pool        = var.external_network_name
  description = "${var.cluster_name}-cp-${count.index + 1}"
}

resource "openstack_networking_floatingip_associate_v2" "controlplane" {
  count       = length(openstack_networking_floatingip_v2.controlplane)
  floating_ip = openstack_networking_floatingip_v2.controlplane[count.index].address
  port_id     = openstack_networking_port_v2.controlplane[count.index].id

  depends_on = [openstack_networking_router_interface_v2.this]
}
