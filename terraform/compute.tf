data "oci_core_images" "ubuntu" {
  compartment_id           = local.target_compartment_id
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.compute_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

data "oci_core_volume_backup_policies" "bronze" {
  filter {
    name   = "display_name"
    values = ["bronze"]
  }
}

resource "oci_core_instance" "qtt" {
  #checkov:skip=CKV_OCI_3:OCI Always Free excludes paid Vault KMS CMK; Oracle-managed encryption in transit and at rest enabled
  availability_domain                 = data.oci_identity_availability_domains.ads.availability_domains[var.availability_domain_index].name
  compartment_id                      = local.target_compartment_id
  display_name                        = "${var.project_name}-${var.environment}-vm"
  shape                               = var.compute_shape
  is_pv_encryption_in_transit_enabled = true

  dynamic "shape_config" {
    for_each = var.compute_shape == "VM.Standard.A1.Flex" ? [1] : []
    content {
      ocpus         = var.a1_ocpus
      memory_in_gbs = var.a1_memory_gb
    }
  }

  create_vnic_details {
    subnet_id                 = oci_core_subnet.public_subnet.id
    assign_public_ip          = true
    assign_private_dns_record = true
    display_name              = "${var.project_name}-${var.environment}-vnic"
    hostname_label            = "${var.project_name}${var.environment}"
    nsg_ids                   = [oci_core_network_security_group.app_nsg.id]
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu.images[0].id
    boot_volume_size_in_gbs = var.boot_volume_size_gb
  }

  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }

  launch_options {
    boot_volume_type                    = "PARAVIRTUALIZED"
    firmware                            = "UEFI_64"
    is_consistent_volume_naming_enabled = true
    is_pv_encryption_in_transit_enabled = true
    network_type                        = "PARAVIRTUALIZED"
    remote_data_volume_type             = "PARAVIRTUALIZED"
  }

  metadata = {
    ssh_authorized_keys = trimspace(var.ssh_public_key)
    user_data           = base64encode(file("${path.module}/../cloud-init/bootstrap.yaml"))
  }

  freeform_tags = local.common_tags
}

resource "oci_core_volume" "data" {
  #checkov:skip=CKV_OCI_3:OCI Always Free excludes paid Vault KMS CMK; Oracle-managed encryption in transit and at rest enabled
  count               = var.data_volume_size_gb > 0 ? 1 : 0
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.availability_domain_index].name
  compartment_id      = local.target_compartment_id
  display_name        = "${var.project_name}-${var.environment}-data-vol"
  size_in_gbs         = var.data_volume_size_gb
  backup_policy_id    = data.oci_core_volume_backup_policies.bronze.volume_backup_policies[0].id
  freeform_tags       = local.common_tags
}

resource "oci_core_volume_attachment" "data_attach" {
  count                               = var.data_volume_size_gb > 0 ? 1 : 0
  attachment_type                     = "paravirtualized"
  instance_id                         = oci_core_instance.qtt.id
  volume_id                           = oci_core_volume.data[0].id
  is_pv_encryption_in_transit_enabled = true
}
