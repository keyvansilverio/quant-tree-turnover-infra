output "compartment_id" {
  description = "Target OCI compartment OCID."
  value       = local.target_compartment_id
}

output "vcn_id" {
  description = "VCN OCID."
  value       = oci_core_vcn.qtt.id
}

output "public_subnet_id" {
  description = "Public subnet OCID."
  value       = oci_core_subnet.public_subnet.id
}

output "private_subnet_id" {
  description = "Private subnet OCID."
  value       = oci_core_subnet.private_subnet.id
}

output "instance_id" {
  description = "Compute instance OCID."
  value       = oci_core_instance.qtt.id
}

output "instance_public_ip" {
  description = "Public IPv4 address of the Quant Tree Turnover instance."
  value       = oci_core_instance.qtt.public_ip
}

output "instance_private_ip" {
  description = "Private IPv4 address of the Quant Tree Turnover instance."
  value       = oci_core_instance.qtt.private_ip
}

output "backup_bucket_name" {
  description = "Private Object Storage bucket name for encrypted SQLite backups."
  value       = oci_objectstorage_bucket.backups.name
}

output "object_storage_namespace" {
  description = "OCI Object Storage namespace."
  value       = data.oci_objectstorage_namespace.ns.namespace
}

output "load_balancer_ip" {
  description = "Public IP of optional Always Free flexible Load Balancer (null if disabled)."
  value       = var.enable_load_balancer ? oci_load_balancer_load_balancer.qtt[0].ip_address_details[0].ip_address : null
}
