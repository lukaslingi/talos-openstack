terraform {
  required_version = ">= 1.10.0"

  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = "~> 3.4"
    }
    talos = {
      source  = "siderolabs/talos"
      version = "~> 0.12.0"
    }
  }

  # Remote-State im S3-kompatiblen Object Storage der OpenStack-Cloud (Ceph RGW / Swift s3api).
  # Werte kommen pro Umgebung aus environments/<env>/backend.hcl (partial configuration).
  # WICHTIG: Der State enthält sämtliche Cluster-Secrets – Bucket privat halten und Versionierung aktivieren.
  backend "s3" {}
}

provider "openstack" {
  # Leer = Authentifizierung über OS_*-Umgebungsvariablen (empfohlen: Application Credentials).
  # Alternativ einen Eintrag aus clouds.yaml verwenden.
  cloud = var.openstack_cloud
}

provider "talos" {}
