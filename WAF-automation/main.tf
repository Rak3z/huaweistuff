# ╔══════════╗
# ║ bW9haQ== ║
# ╟----------╚═══════════════════════════════════╗
# ║ simple http config with waf to add later SSL ║
# ╚══════════════════════════════════════════════╝

# ╔══════════════════════╗
# ║ Provider key config  ║
# ╚══════════════════════╝

provider "huaweicloud" {
  region     = "la-south-2"
  access_key = "HPUAJPOZ7QKFXJE63PXT"
  secret_key = "015TwUwp69gdJFHjJYIeZrJVpnpl5Rib7jROoxTN"
}
variable "description" {
  type = string
  default = "creado desde terraform"
}


# ╔══════════════════════╗
# ║ VPC's configuration  ║
# ╚══════════════════════╝
resource "huaweicloud_vpc" "vpc" {
  name = "VPC-DMZ"
  cidr = "192.168.0.0/16"
  description = var.description
}

resource "huaweicloud_networking_secgroup" "ECS_secgroup" {
  name        = "ECS_group"
  description = var.description
}

resource "huaweicloud_vpc_subnet" "ECSnet" {
  name = "subnet-ECS"
  cidr = "192.168.1.0/24"
  gateway_ip        = "192.168.0.1"
  vpc_id            = huaweicloud_vpc.vpc.id
  description = var.description
}
resource "huaweicloud_vpc_subnet" "ELBnet" {
  name = "subnet-ELB"
  cidr = "192.168.1.0/24"
  gateway_ip        = "192.168.1.1"
  vpc_id            = huaweicloud_vpc.vpc.id
  description = var.description
}

resource "huaweicloud_vpc_bandwidth" "Bwtest" {
  name = "myBandwith"
  size = 5
}

resource "huaweicloud_vpc_eip" "EIPshared" {
  publicip {
    type = "5_bgp"
  }

  bandwidth {
    share_type = "WHOLE"
    id         = huaweicloud_vpc_bandwidth.Bwtest.id
  }
  depends_on = [
    huaweicloud_vpc_bandwidth.Bwtest
  ]

}
# ╔══════════════════════╗
# ║ ECS configuration    ║
# ╚══════════════════════╝

data "huaweicloud_compute_flavors" "myflavor" {
  availability_zone = "la-south-2a"
  performance_type  = "normal"
  cpu_core_count    = 2
  memory_size       = 4
}
data "huaweicloud_images_image" "myimage" {
  name        = "Ubuntu 18.04 server 64bit"
  most_recent = true
}
resource "huaweicloud_compute_instance" "basic" {
  name               = "basic"
  image_id           = data.huaweicloud_images_image.myimage.id
  flavor_id          = data.huaweicloud_compute_flavors.myflavor.ids[0]
  security_group_ids = [huaweicloud_networking_secgroup.ECS_secgroup.id]
  availability_zone  = "la-south-2a"
  description = var.description
  depends_on = [
    huaweicloud_networking_secgroup.ECS_secgroup,
    huaweicloud_vpc_subnet.ECSnet
  ]

  network {
    uuid = huaweicloud_vpc_subnet.ECSnet.id
  }
}

# ╔══════════════════════╗
# ║ ELB configuration    ║
# ╚══════════════════════╝

resource "huaweicloud_elb_loadbalancer" "ELB" {
  name        = "balanceame"
  description = var.description

  vpc_id            = huaweicloud_vpc.vpc.id
  ipv4_subnet_id    = huaweicloud_vpc_subnet.ELBnet.id

  l4_flavor_id = "Small I"
  l7_flavor_id = "Small I"

  ipv4_eip_id =  huaweicloud_vpc_eip.EIPshared.id

  depends_on = [
    huaweicloud_vpc.vpc,
    huaweicloud_vpc_subnet.ELBnet,
    huaweicloud_vpc_eip.EIPshared
  ] 
  availability_zone = [
    "la-south-2a"
  ]
}


# ╔══════════════════════╗
# ║ WAF configuration    ║
# ╚══════════════════════╝
# ╔══════════════════════╗
# ║ DNS configuration    ║
# ╚══════════════════════╝

resource "huaweicloud_dns_zone" "test" {
  name        = "mizona.hwc.cl"
  zone_type   = "public"
  ttl         = 3000
  description = var.description
}
