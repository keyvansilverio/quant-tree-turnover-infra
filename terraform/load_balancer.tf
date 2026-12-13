resource "oci_load_balancer_load_balancer" "qtt" {
  count          = var.enable_load_balancer ? 1 : 0
  compartment_id = local.target_compartment_id
  display_name   = "${var.project_name}-${var.environment}-lb"
  shape          = "flexible"

  shape_details {
    minimum_bandwidth_in_mbps = 10
    maximum_bandwidth_in_mbps = var.lb_max_bandwidth_mbps
  }

  subnet_ids                 = [oci_core_subnet.public_subnet.id]
  is_private                 = false
  network_security_group_ids = [oci_core_network_security_group.app_nsg.id]
  freeform_tags              = local.common_tags
}

resource "oci_load_balancer_backend_set" "qtt_bs" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = oci_load_balancer_load_balancer.qtt[0].id
  name             = "qtt_backend_set"
  policy           = "ROUND_ROBIN"

  health_checker {
    protocol          = "HTTP"
    port              = var.app_port
    url_path          = "/health/ready"
    return_code       = 200
    interval_ms       = 15000
    timeout_in_millis = 5000
    retries           = 3
  }
}

resource "oci_load_balancer_backend" "qtt_backend" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = oci_load_balancer_load_balancer.qtt[0].id
  backendset_name  = oci_load_balancer_backend_set.qtt_bs[0].name
  ip_address       = oci_core_instance.qtt.private_ip
  port             = var.app_port
  backup           = false
  drain            = false
  offline          = false
  weight           = 1
}

resource "oci_load_balancer_listener" "qtt_http" {
  #checkov:skip=CKV_OCI_10:Caddy handles TLS termination on instance or optional LB TLS cert is attached when domain is configured
  count                    = var.enable_load_balancer ? 1 : 0
  load_balancer_id         = oci_load_balancer_load_balancer.qtt[0].id
  name                     = "qtt_http_listener"
  default_backend_set_name = oci_load_balancer_backend_set.qtt_bs[0].name
  port                     = 80
  protocol                 = "HTTP"
}
