# S3-kompatibler Object Storage der OpenStack-Cloud (Ceph RGW oder Swift mit s3api).
# Zugangsdaten: `openstack ec2 credentials create` -> als AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY setzen.
bucket = "terraform-state"
key    = "talos/prod/terraform.tfstate"
region = "RegionOne"

endpoints = {
  s3 = "https://object-store.example.com"
}

use_path_style              = true
skip_credentials_validation = true
skip_region_validation      = true
skip_requesting_account_id  = true
skip_metadata_api_check     = true
skip_s3_checksum            = true

# State-Locking ohne DynamoDB (Terraform >= 1.10). Benötigt Conditional Writes (If-None-Match)
# im Object Storage – bei älterem Ceph/Swift auskommentieren; die Pipeline serialisiert ohnehin.
use_lockfile = true
