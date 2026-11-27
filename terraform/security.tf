resource "openstack_networking_secgroup_v2" "cluster" {
  name        = "${var.cluster_name}-nodes"
  description = "Talos/Kubernetes-Nodes ${var.cluster_name}"
}

# Alles innerhalb des Clusters erlauben (etcd, kubelet, trustd, CNI, NodePorts, ...)
resource "openstack_networking_secgroup_rule_v2" "intra_cluster" {
  security_group_id = openstack_networking_secgroup_v2.cluster.id
  direction         = "ingress"
  ethertype         = "IPv4"
  remote_group_id   = openstack_networking_secgroup_v2.cluster.id
  description       = "intra-cluster"
}

# Kubernetes- und Talos-API aus dem eigenen Subnetz (Octavia-Amphorae, Health-Checks, Bastion)
resource "openstack_networking_secgroup_rule_v2" "api_from_subnet" {
  for_each = toset(["6443", "50000"])

  security_group_id = openstack_networking_secgroup_v2.cluster.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = tonumber(each.value)
  port_range_max    = tonumber(each.value)
  remote_ip_prefix  = local.subnet_cidr
  description       = "api ${each.value} from subnet"
}

# Kubernetes- und Talos-API von Admin-Netzen / CI-Runnern
resource "openstack_networking_secgroup_rule_v2" "api_from_admin" {
  for_each = {
    for pair in setproduct(var.admin_cidrs, ["6443", "50000"]) :
    "${pair[0]}-${pair[1]}" => { cidr = pair[0], port = tonumber(pair[1]) }
  }

  security_group_id = openstack_networking_secgroup_v2.cluster.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = each.value.port
  port_range_max    = each.value.port
  remote_ip_prefix  = each.value.cidr
  description       = "api ${each.value.port} from ${each.value.cidr}"
}
