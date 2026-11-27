# ---------------------------------------------------------------------------
# Allgemein
# ---------------------------------------------------------------------------

variable "cluster_name" {
  description = "Name des Clusters; wird als Präfix für alle OpenStack-Ressourcen verwendet."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.cluster_name))
    error_message = "cluster_name: nur Kleinbuchstaben, Ziffern und '-', max. 32 Zeichen."
  }
}

variable "openstack_cloud" {
  description = "Optionaler Eintrag aus clouds.yaml. null = Authentifizierung über OS_*-Umgebungsvariablen."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# Talos / Kubernetes
# ---------------------------------------------------------------------------

variable "talos_version" {
  description = "Talos-Version (mit führendem v), z. B. v1.14.7."
  type        = string
  default     = "v1.14.7"
}

variable "kubernetes_version" {
  description = "Kubernetes-Version ohne v (z. B. 1.34.2). null = Default der gewählten Talos-Version."
  type        = string
  default     = null
}

variable "talos_extensions" {
  description = "Offizielle System-Extensions für das Image-Factory-Schematic."
  type        = list(string)
  default     = ["siderolabs/qemu-guest-agent"]
}

variable "talos_extra_kernel_args" {
  description = "Zusätzliche Kernel-Argumente für das Image-Factory-Schematic."
  type        = list(string)
  default     = []
}

variable "install_disk" {
  description = "Systemplatte im Gast (virtio-blk = /dev/vda, virtio-scsi = /dev/sda). Relevant für Upgrades."
  type        = string
  default     = "/dev/vda"
}

variable "environment_patch_dir" {
  description = "Optionales Verzeichnis (relativ zum terraform/-Verzeichnis) mit umgebungsspezifischen Patches (Unterordner common/, controlplane/, worker/)."
  type        = string
  default     = null
}

variable "config_via_user_data" {
  description = <<-EOT
    true  = Machine-Config wird beim Erstellen als user_data übergeben (Node konfiguriert sich selbst).
    false = Node bootet in den Maintenance-Mode, Terraform spielt die Config über die Talos-API ein.
    Hinweis: user_data ist für alle Nutzer mit Nova-Zugriff im Projekt lesbar und enthält Secrets.
  EOT
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Image
# ---------------------------------------------------------------------------

variable "image_id" {
  description = "Vorhandenes Glance-Image verwenden statt es aus der Image Factory hochzuladen."
  type        = string
  default     = null
}

variable "image_visibility" {
  description = "Sichtbarkeit des hochgeladenen Images (private, shared, community, public)."
  type        = string
  default     = "private"
}

variable "image_properties" {
  description = "Zusätzliche Glance-Properties für das Talos-Image."
  type        = map(string)
  default = {
    hw_qemu_guest_agent = "yes"
    os_distro           = "talos"
  }
}

# ---------------------------------------------------------------------------
# Netzwerk
# ---------------------------------------------------------------------------

variable "create_network" {
  description = "true = eigenes Netz, Subnetz und Router anlegen; false = vorhandenes Netz nutzen."
  type        = bool
  default     = true
}

variable "network_cidr" {
  description = "CIDR des neu anzulegenden Subnetzes (nur bei create_network = true)."
  type        = string
  default     = "10.42.0.0/24"
}

variable "dns_nameservers" {
  description = "DNS-Server für das neue Subnetz."
  type        = list(string)
  default     = ["1.1.1.1", "9.9.9.9"]
}

variable "existing_network_id" {
  description = "ID eines vorhandenen Netzes (nur bei create_network = false)."
  type        = string
  default     = null
}

variable "existing_subnet_id" {
  description = "ID eines vorhandenen Subnetzes (nur bei create_network = false)."
  type        = string
  default     = null
}

variable "external_network_name" {
  description = "Name des externen (Provider-)Netzes für Router und Floating IPs. null = keine externe Anbindung."
  type        = string
  default     = null
}

variable "admin_cidrs" {
  description = "CIDRs, die auf Kubernetes-API (6443) und Talos-API (50000) zugreifen dürfen. Muss die Egress-IP des Woodpecker-Agents enthalten."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# API-Endpunkt
# ---------------------------------------------------------------------------

variable "api_endpoint_mode" {
  description = "octavia = Octavia-Loadbalancer vor den Control-Planes; vip = Talos-Layer2-VIP (ohne Octavia)."
  type        = string
  default     = "octavia"

  validation {
    condition     = contains(["octavia", "vip"], var.api_endpoint_mode)
    error_message = "api_endpoint_mode muss 'octavia' oder 'vip' sein."
  }
}

variable "vip_link" {
  description = "Interface-Name im Talos-Node, auf dem die VIP angekündigt wird (nur api_endpoint_mode = vip)."
  type        = string
  default     = "eth0"
}

variable "octavia_provider" {
  description = "Octavia-Provider (z. B. amphora oder ovn). null = Cloud-Default."
  type        = string
  default     = null
}

variable "api_floating_ip" {
  description = "Floating IP für den API-Endpunkt (LB bzw. VIP) anlegen."
  type        = bool
  default     = true
}

variable "node_floating_ips" {
  description = "Floating IPs für alle Control-Plane-Nodes (nur nötig, wenn Terraform die Nodes sonst nicht erreicht)."
  type        = bool
  default     = false
}

variable "api_dns_name" {
  description = "Optionaler DNS-Name für die Kubernetes-API. Wird als Endpoint und SAN verwendet."
  type        = string
  default     = null
}

variable "extra_cert_sans" {
  description = "Zusätzliche SANs für Kubernetes- und Talos-API-Zertifikate."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Compute
# ---------------------------------------------------------------------------

variable "controlplane_count" {
  description = "Anzahl Control-Plane-Nodes (1 oder 3 bzw. 5 für HA)."
  type        = number
  default     = 3

  validation {
    condition     = var.controlplane_count >= 1 && var.controlplane_count % 2 == 1
    error_message = "controlplane_count muss ungerade und >= 1 sein (etcd-Quorum)."
  }
}

variable "controlplane_flavor" {
  description = "Flavor der Control-Plane-Nodes (min. 2 vCPU / 4 GB RAM)."
  type        = string
}

variable "worker_count" {
  description = "Anzahl Worker-Nodes."
  type        = number
  default     = 3
}

variable "worker_flavor" {
  description = "Flavor der Worker-Nodes."
  type        = string
}

variable "boot_from_volume" {
  description = "Nodes von Cinder-Volumes booten (nötig, wenn die Flavors keine/zu kleine Root-Disk haben)."
  type        = bool
  default     = true
}

variable "controlplane_volume_size" {
  description = "Größe des Boot-Volumes der Control-Planes in GB."
  type        = number
  default     = 40
}

variable "worker_volume_size" {
  description = "Größe des Boot-Volumes der Worker in GB."
  type        = number
  default     = 100
}

variable "volume_type" {
  description = "Cinder-Volume-Typ für Boot-Volumes. null = Default."
  type        = string
  default     = null
}

variable "availability_zones" {
  description = "Availability Zones, auf die die Nodes reihum verteilt werden. Leer = Default-AZ."
  type        = list(string)
  default     = []
}

variable "server_group_policy" {
  description = "Policy der Server-Gruppen (soft-anti-affinity, anti-affinity, ...)."
  type        = string
  default     = "soft-anti-affinity"
}
