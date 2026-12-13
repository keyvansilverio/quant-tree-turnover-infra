resource "oci_database_autonomous_database" "qtt" {
  #checkov:skip=CKV_OCI_18:Restricted to public app subnet CIDR 10.20.1.0/24 with mTLS required
  count                       = var.enable_autonomous_db ? 1 : 0
  compartment_id              = local.target_compartment_id
  db_name                     = "qttdb${var.environment}"
  display_name                = "${var.project_name}-${var.environment}-adb"
  admin_password              = var.adb_admin_password
  db_workload                 = "OLTP"
  is_free_tier                = true
  compute_model               = "ECPU"
  compute_count               = 2
  data_storage_size_in_gb     = 20
  is_mtls_connection_required = true
  subnet_id                   = oci_core_subnet.private_subnet.id
  whitelisted_ips             = [oci_core_subnet.public_subnet.cidr_block]
  freeform_tags               = local.common_tags
}
