# Talos-Image über die Image Factory bauen lassen und nach Glance hochladen.

resource "talos_image_factory_schematic" "this" {
  schematic = yamlencode({
    customization = {
      extraKernelArgs = var.talos_extra_kernel_args
      systemExtensions = {
        officialExtensions = var.talos_extensions
      }
    }
  })
}

data "talos_image_factory_urls" "this" {
  talos_version = var.talos_version
  schematic_id  = talos_image_factory_schematic.this.id
  platform      = "openstack"
  architecture  = "amd64"
}

resource "openstack_images_image_v2" "talos" {
  count = var.image_id == null ? 1 : 0

  name             = "talos-${var.talos_version}-${substr(talos_image_factory_schematic.this.id, 0, 8)}"
  image_source_url = data.talos_image_factory_urls.this.urls.disk_image # openstack-amd64.raw.xz
  decompress       = true
  container_format = "bare"
  disk_format      = "raw"
  visibility       = var.image_visibility
  properties       = var.image_properties

  timeouts {
    create = "30m"
  }
}

locals {
  image_id        = var.image_id != null ? var.image_id : openstack_images_image_v2.talos[0].id
  installer_image = data.talos_image_factory_urls.this.urls.installer
}
