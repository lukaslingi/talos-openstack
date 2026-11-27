resource "openstack_compute_servergroup_v2" "controlplane" {
  name     = "${var.cluster_name}-controlplane"
  policies = [var.server_group_policy]
}

resource "openstack_compute_servergroup_v2" "worker" {
  name     = "${var.cluster_name}-worker"
  policies = [var.server_group_policy]
}

resource "openstack_compute_instance_v2" "controlplane" {
  count = var.controlplane_count

  name              = "${var.cluster_name}-cp-${count.index + 1}"
  flavor_name       = var.controlplane_flavor
  image_id          = var.boot_from_volume ? null : local.image_id
  availability_zone = length(var.availability_zones) > 0 ? element(var.availability_zones, count.index) : null
  user_data         = var.config_via_user_data ? data.talos_machine_configuration.controlplane.machine_configuration : null

  metadata = {
    cluster = var.cluster_name
    role    = "controlplane"
  }

  network {
    port = openstack_networking_port_v2.controlplane[count.index].id
  }

  dynamic "block_device" {
    for_each = var.boot_from_volume ? [1] : []
    content {
      uuid                  = local.image_id
      source_type           = "image"
      destination_type      = "volume"
      volume_size           = var.controlplane_volume_size
      volume_type           = var.volume_type
      boot_index            = 0
      delete_on_termination = true
    }
  }

  scheduler_hints {
    group = openstack_compute_servergroup_v2.controlplane.id
  }

  lifecycle {
    # Config-Änderungen laufen über talos_machine_configuration_apply,
    # Talos-Upgrades über `talosctl upgrade` – nicht über Neuaufbau der VM.
    ignore_changes = [user_data, image_id, block_device]
  }
}

resource "openstack_compute_instance_v2" "worker" {
  count = var.worker_count

  name              = "${var.cluster_name}-worker-${count.index + 1}"
  flavor_name       = var.worker_flavor
  image_id          = var.boot_from_volume ? null : local.image_id
  availability_zone = length(var.availability_zones) > 0 ? element(var.availability_zones, count.index) : null
  user_data         = var.config_via_user_data ? data.talos_machine_configuration.worker.machine_configuration : null

  metadata = {
    cluster = var.cluster_name
    role    = "worker"
  }

  network {
    port = openstack_networking_port_v2.worker[count.index].id
  }

  dynamic "block_device" {
    for_each = var.boot_from_volume ? [1] : []
    content {
      uuid                  = local.image_id
      source_type           = "image"
      destination_type      = "volume"
      volume_size           = var.worker_volume_size
      volume_type           = var.volume_type
      boot_index            = 0
      delete_on_termination = true
    }
  }

  scheduler_hints {
    group = openstack_compute_servergroup_v2.worker.id
  }

  lifecycle {
    ignore_changes = [user_data, image_id, block_device]
  }
}
