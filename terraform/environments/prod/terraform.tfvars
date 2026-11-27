cluster_name  = "prod"
talos_version = "v1.14.7"
# kubernetes_version = "1.34.2"   # leer lassen = Default der Talos-Version

# --- Netzwerk -------------------------------------------------------------
create_network        = true
network_cidr          = "10.42.0.0/24"
dns_nameservers       = ["1.1.1.1", "9.9.9.9"]
external_network_name = "public" # Name des externen Netzes eurer Cloud anpassen

# Wer darf auf 6443/50000? (Büro/VPN, Runner-Egress-IPs)
admin_cidrs = ["203.0.113.0/24"]

# --- API-Endpunkt ---------------------------------------------------------
api_endpoint_mode = "octavia" # oder "vip", falls kein Octavia vorhanden
# octavia_provider = "amphora"
api_floating_ip   = true
node_floating_ips = false
# api_dns_name    = "k8s.prod.example.com"

# --- Nodes ----------------------------------------------------------------
controlplane_count  = 3
controlplane_flavor = "m1.large" # min. 2 vCPU / 4 GB
worker_count        = 3
worker_flavor       = "m1.xlarge"

boot_from_volume         = true
controlplane_volume_size = 40
worker_volume_size       = 100
# volume_type            = "ssd"
# availability_zones     = ["az1", "az2", "az3"]

# Umgebungsspezifische Talos-Patches (environments/prod/patches/{common,controlplane,worker}/*.yaml)
environment_patch_dir = "environments/prod/patches"
