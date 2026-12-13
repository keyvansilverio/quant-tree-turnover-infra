resource "oci_objectstorage_bucket" "backups" {
  #checkov:skip=CKV_OCI_9:OCI Always Free excludes paid KMS CMK; backups are client-side AES-256-CBC PBKDF2 encrypted
  compartment_id        = local.target_compartment_id
  namespace             = data.oci_objectstorage_namespace.ns.namespace
  name                  = "${var.project_name}-${var.environment}-backups"
  access_type           = "NoPublicAccess"
  versioning            = "Enabled"
  object_events_enabled = true
  storage_tier          = "Standard"
  freeform_tags         = local.common_tags
}

resource "oci_objectstorage_object_lifecycle_policy" "backups_lifecycle" {
  namespace = data.oci_objectstorage_namespace.ns.namespace
  bucket    = oci_objectstorage_bucket.backups.name

  rules {
    action      = "DELETE"
    is_enabled  = true
    name        = "expire-old-backups"
    target      = "objects"
    time_amount = var.backup_retention_days
    time_unit   = "DAYS"
    object_name_filter {
      inclusion_prefixes = ["backups/"]
    }
  }

  rules {
    action      = "ABORT"
    is_enabled  = true
    name        = "abort-incomplete-multipart"
    target      = "multipart-uploads"
    time_amount = 1
    time_unit   = "DAYS"
  }
}
