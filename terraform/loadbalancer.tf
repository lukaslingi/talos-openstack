# Octavia-Loadbalancer für Kubernetes-API (6443) und Talos-API (50000).
# Nur aktiv bei api_endpoint_mode = "octavia".

locals {
  vip_mode     = var.api_endpoint_mode == "vip"
  octavia_mode = var.api_endpoint_mode == "octavia"
  lb_ports     = local.octavia_mode ? toset(["6443", "50000"]) : toset([])

  lb_members = {
    for pair in setproduct(tolist(local.lb_ports), range(var.controlplane_count)) :
    "${pair[0]}-${pair[1]}" => { port = pair[0], index = pair[1] }
  }
}

resource "openstack_lb_loadbalancer_v2" "api" {
  count                 = local.octavia_mode ? 1 : 0
  name                  = "${var.cluster_name}-api"
  vip_subnet_id         = local.subnet_id
  loadbalancer_provider = var.octavia_provider

  timeouts {
    create = "20m"
  }
}

resource "openstack_lb_listener_v2" "api" {
  for_each = local.lb_ports

  name            = "${var.cluster_name}-api-${each.value}"
  loadbalancer_id = openstack_lb_loadbalancer_v2.api[0].id
  protocol        = "TCP"
  protocol_port   = tonumber(each.value)
  # Bei Amphora sieht die Security Group nur die Amphora-IP – daher hier filtern.
  allowed_cidrs = length(var.admin_cidrs) > 0 ? concat(var.admin_cidrs, [local.subnet_cidr]) : null

  # Lange Watch-/Log-Streams nicht abschneiden (vom OVN-Provider nicht unterstützt)
  timeout_client_data = var.octavia_provider == "ovn" ? null : 3600000
  timeout_member_data = var.octavia_provider == "ovn" ? null : 3600000
}

resource "openstack_lb_pool_v2" "api" {
  for_each = local.lb_ports

  name        = "${var.cluster_name}-api-${each.value}"
  listener_id = openstack_lb_listener_v2.api[each.key].id
  protocol    = "TCP"
  lb_method   = var.octavia_provider == "ovn" ? "SOURCE_IP_PORT" : "ROUND_ROBIN"
}

resource "openstack_lb_monitor_v2" "api" {
  for_each = local.lb_ports

  pool_id     = openstack_lb_pool_v2.api[each.key].id
  type        = "TCP"
  delay       = 10
  timeout     = 5
  max_retries = 3
}

resource "openstack_lb_member_v2" "api" {
  for_each = local.lb_members

  pool_id       = openstack_lb_pool_v2.api[each.value.port].id
  address       = openstack_networking_port_v2.controlplane[each.value.index].all_fixed_ips[0]
  protocol_port = tonumber(each.value.port)
  subnet_id     = local.subnet_id
}
