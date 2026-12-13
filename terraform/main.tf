locals {
  target_compartment_id = var.create_compartment ? oci_identity_compartment.qtt[0].id : (
    var.compartment_ocid != "" ? var.compartment_ocid : var.tenancy_ocid
  )
  policy_scope = local.target_compartment_id == var.tenancy_ocid ? "tenancy" : "compartment id ${local.target_compartment_id}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
    CostTier    = "always-free"
  }
}

resource "oci_identity_compartment" "qtt" {
  count          = var.create_compartment ? 1 : 0
  compartment_id = var.compartment_ocid != "" ? var.compartment_ocid : var.tenancy_ocid
  description    = "Dedicated compartment for Quant Tree Turnover Always Free infrastructure"
  name           = "${var.compartment_name}-${var.environment}"
  enable_delete  = false
  freeform_tags  = local.common_tags
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_objectstorage_namespace" "ns" {
  compartment_id = local.target_compartment_id
}

resource "oci_identity_dynamic_group" "qtt_instance" {
  compartment_id = var.tenancy_ocid
  description    = "Dynamic group matching the single Quant Tree Turnover compute instance"
  name           = "${var.project_name}-${var.environment}-instance-dg"
  matching_rule  = "instance.id = '${oci_core_instance.qtt.id}'"
  freeform_tags  = local.common_tags
}

resource "oci_identity_policy" "qtt_backup_policy" {
  compartment_id = var.tenancy_ocid
  description    = "Least-privilege policy allowing qtt instance to write encrypted backups only to the backup bucket"
  name           = "${var.project_name}-${var.environment}-backup-policy"

  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.qtt_instance.name} to manage objects in ${local.policy_scope} where all {target.bucket.name='${oci_objectstorage_bucket.backups.name}', any {request.permission='OBJECT_CREATE', request.permission='OBJECT_INSPECT', request.permission='OBJECT_READ', request.permission='OBJECT_OVERWRITE'}}",
  ]

  freeform_tags = local.common_tags
}
