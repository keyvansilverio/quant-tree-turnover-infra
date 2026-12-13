data "oci_core_services" "all_oci_services" {
  count = var.enable_service_gateway ? 1 : 0

  filter {
    name   = "name"
    values = [".*All .* Services In Oracle Services Network"]
    regex  = true
  }
}

resource "oci_core_vcn" "qtt" {
  compartment_id = local.target_compartment_id
  cidr_blocks    = ["10.20.0.0/16"]
  display_name   = "${var.project_name}-${var.environment}-vcn"
  dns_label      = "qttvcn"
  freeform_tags  = local.common_tags
}

resource "oci_core_internet_gateway" "igw" {
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-igw"
  enabled        = true
  freeform_tags  = local.common_tags
}

# Service Gateway is optional (Free Tier tenancies have quota 0; public subnet reaches Object Storage via IGW HTTPS).
# NOTE: NAT Gateway (oci_core_nat_gateway) is strictly omitted because it is NOT Always Free.
resource "oci_core_service_gateway" "sgw" {
  count          = var.enable_service_gateway ? 1 : 0
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-sgw"

  services {
    service_id = data.oci_core_services.all_oci_services[0].services[0].id
  }

  freeform_tags = local.common_tags
}

resource "oci_core_route_table" "public_rt" {
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-public-rt"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.igw.id
    description       = "Public internet egress via Always Free Internet Gateway"
  }

  dynamic "route_rules" {
    for_each = var.enable_service_gateway ? [1] : []
    content {
      destination       = data.oci_core_services.all_oci_services[0].services[0].cidr_block
      destination_type  = "SERVICE_CIDR_BLOCK"
      network_entity_id = oci_core_service_gateway.sgw[0].id
      description       = "Private OCI Object Storage access via Service Gateway"
    }
  }

  freeform_tags = local.common_tags
}

resource "oci_core_route_table" "private_rt" {
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-private-rt"

  dynamic "route_rules" {
    for_each = var.enable_service_gateway ? [1] : []
    content {
      destination       = data.oci_core_services.all_oci_services[0].services[0].cidr_block
      destination_type  = "SERVICE_CIDR_BLOCK"
      network_entity_id = oci_core_service_gateway.sgw[0].id
      description       = "Oracle Services Network access via Service Gateway (no paid NAT Gateway)"
    }
  }

  freeform_tags = local.common_tags
}

resource "oci_core_security_list" "public_sl" {
  #checkov:skip=CKV_OCI_17:Stateful rules required so outbound HTTPS/apt/feed connections do not require opening 1024-65535 inbound
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-public-sl"

  ingress_security_rules {
    description = "SSH restricted strictly to operator /32 CIDR"
    protocol    = "6"
    source      = var.ssh_allowed_cidr
    stateless   = false

    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    description = "HTTP for ACME TLS challenge and HTTPS redirect"
    protocol    = "6"
    source      = "0.0.0.0/0"
    stateless   = false

    tcp_options {
      min = 80
      max = 80
    }
  }

  ingress_security_rules {
    description = "HTTPS traffic to Caddy reverse proxy"
    protocol    = "6"
    source      = "0.0.0.0/0"
    stateless   = false

    tcp_options {
      min = 443
      max = 443
    }
  }

  egress_security_rules {
    description      = "HTTPS egress for package updates, container pulls, and market feeds"
    protocol         = "6"
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    stateless        = false

    tcp_options {
      min = 443
      max = 443
    }
  }

  egress_security_rules {
    description      = "HTTP egress for Ubuntu apt repositories"
    protocol         = "6"
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    stateless        = false

    tcp_options {
      min = 80
      max = 80
    }
  }

  egress_security_rules {
    description      = "DNS resolution (UDP/53)"
    protocol         = "17"
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    stateless        = false

    udp_options {
      min = 53
      max = 53
    }
  }

  egress_security_rules {
    description      = "NTP clock sync (UDP/123)"
    protocol         = "17"
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    stateless        = false

    udp_options {
      min = 123
      max = 123
    }
  }

  dynamic "egress_security_rules" {
    for_each = var.enable_service_gateway ? [1] : []
    content {
      description      = "OCI Object Storage egress via Service Gateway"
      protocol         = "6"
      destination      = data.oci_core_services.all_oci_services[0].services[0].cidr_block
      destination_type = "SERVICE_CIDR_BLOCK"
      stateless        = false

      tcp_options {
        min = 443
        max = 443
      }
    }
  }

  freeform_tags = local.common_tags
}

resource "oci_core_security_list" "private_sl" {
  #checkov:skip=CKV_OCI_17:Stateful rules restrict private DB ingress to established subnet flows without opening ephemeral inbound ports
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-private-sl"

  ingress_security_rules {
    description = "Autonomous DB mTLS from public app subnet only"
    protocol    = "6"
    source      = "10.20.1.0/24"
    stateless   = false

    tcp_options {
      min = 1522
      max = 1522
    }
  }

  dynamic "egress_security_rules" {
    for_each = var.enable_service_gateway ? [1] : []
    content {
      description      = "Oracle Services Network egress via Service Gateway"
      protocol         = "6"
      destination      = data.oci_core_services.all_oci_services[0].services[0].cidr_block
      destination_type = "SERVICE_CIDR_BLOCK"
      stateless        = false

      tcp_options {
        min = 443
        max = 443
      }
    }
  }

  freeform_tags = local.common_tags
}

resource "oci_core_network_security_group" "app_nsg" {
  compartment_id = local.target_compartment_id
  vcn_id         = oci_core_vcn.qtt.id
  display_name   = "${var.project_name}-${var.environment}-app-nsg"
  freeform_tags  = local.common_tags
}

resource "oci_core_network_security_group_security_rule" "app_ssh_in" {
  #checkov:skip=CKV_OCI_21:Stateful SSH rule restricted to /32 CIDR avoids opening ephemeral return ports
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = var.ssh_allowed_cidr
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = "SSH strictly from var.ssh_allowed_cidr"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_http_in" {
  #checkov:skip=CKV_OCI_21:Stateful HTTP rule avoids opening ephemeral inbound ports for outbound package/feed traffic
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = "Public HTTP (80) for Caddy"

  tcp_options {
    destination_port_range {
      min = 80
      max = 80
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_https_in" {
  #checkov:skip=CKV_OCI_21:Stateful HTTPS rule avoids opening ephemeral inbound ports for outbound package/feed traffic
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"
  stateless                 = false
  description               = "Public HTTPS (443) for Caddy"

  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_https_out" {
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Explicit HTTPS egress"

  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_http_out" {
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Explicit HTTP egress for apt mirrors"

  tcp_options {
    destination_port_range {
      min = 80
      max = 80
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_dns_out" {
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Explicit DNS UDP egress"

  udp_options {
    destination_port_range {
      min = 53
      max = 53
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_ntp_out" {
  network_security_group_id = oci_core_network_security_group.app_nsg.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
  stateless                 = false
  description               = "Explicit NTP UDP egress"

  udp_options {
    destination_port_range {
      min = 123
      max = 123
    }
  }
}

resource "oci_core_subnet" "public_subnet" {
  compartment_id             = local.target_compartment_id
  vcn_id                     = oci_core_vcn.qtt.id
  cidr_block                 = "10.20.1.0/24"
  display_name               = "${var.project_name}-${var.environment}-public-subnet"
  dns_label                  = "qttpub"
  route_table_id             = oci_core_route_table.public_rt.id
  security_list_ids          = [oci_core_security_list.public_sl.id]
  prohibit_public_ip_on_vnic = false
  prohibit_internet_ingress  = false
  freeform_tags              = local.common_tags
}

resource "oci_core_subnet" "private_subnet" {
  compartment_id             = local.target_compartment_id
  vcn_id                     = oci_core_vcn.qtt.id
  cidr_block                 = "10.20.2.0/24"
  display_name               = "${var.project_name}-${var.environment}-private-subnet"
  dns_label                  = "qttpriv"
  route_table_id             = oci_core_route_table.private_rt.id
  security_list_ids          = [oci_core_security_list.private_sl.id]
  prohibit_public_ip_on_vnic = true
  prohibit_internet_ingress  = true
  freeform_tags              = local.common_tags
}
