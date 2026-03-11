# -----------------------------------------------------------------------------
# 1. PROVIDER CONFIGURATION
# -----------------------------------------------------------------------------
# Assuming you are using environment variables for HW_ACCESS_KEY, HW_SECRET_KEY, 
# and HW_REGION, or have configured them in a separate provider.tf file.
provider "huaweicloud" {
  region     = var.region_name
  access_key = var.hw_access_key
  secret_key = var.hw_secret_key
}

# -----------------------------------------------------------------------------
# 2. INPUT VARIABLES (Customize these)
# -----------------------------------------------------------------------------

variable "hw_access_key" {
  description = "Your Huawei Cloud Access Key ID."
  type        = string
  default     = "HPUAGGVUGPGLRBC5DZHF"
}

variable "hw_secret_key" {
  description = "Your Huawei Cloud Secret Access Key."
  type        = string
  # ⚠️ REPLACE this placeholder with your actual Secret Key
  default     = "0muPoSHX1Q6qbPDSN7WgwlrLDDyZ5XRQ6D0l1ZZ9"
  sensitive   = true # Marks the output as sensitive, but it's still in the file
}

variable "region_name" {
  description = "The Huawei Cloud region for deployment."
  type        = string
  default     = "la-south-2" # ⬅️ UPDATE this
}

variable "availability_zone" {
  description = "The Availability Zone for all resources."
  type        = string
  default     = "la-south-2a" # ⬅️ UPDATE this
}
resource "huaweicloud_compute_instance" "ECS" {
  name               = "basic"
  image_id           = "89246c3c-d1dd-4a0c-9e39-7ca3f533e615"
	flavor_id          = "x0.2u.2g"  #or other flavor
  security_group_ids = ["2bb160df-f901-4bea-b255-0d8db85a3122"]
  availability_zone  = "la-south-2a"
	user_data = <<EOF
	#cloud-config
	runcmd:
	  - curl -o /root/ubuntu-hardening.sh https://github.com/AndyHS-506/Ubuntu-Hardening/blob/main/Hardening-Ubuntu-2024.sh
	  - chmod +x /root/ubuntu-hardening.sh
	  - /root/ubuntu-hardening.sh
	EOF
  network {
    uuid = "2950cd29-031c-4f70-814c-685c9b0b6d0f"
  }
}
