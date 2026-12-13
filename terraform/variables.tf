variable "tenancy_ocid" {
  description = "OCI tenancy OCID (root compartment)."
  type        = string

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.oc1\\..+", var.tenancy_ocid))
    error_message = "tenancy_ocid must be a valid OCI tenancy OCID (ocid1.tenancy.oc1...)."
  }
}

variable "compartment_ocid" {
  description = "Existing compartment OCID. Leave empty when create_compartment=true or to target tenancy root."
  type        = string
  default     = ""

  validation {
    condition     = var.compartment_ocid == "" || can(regex("^ocid1\\.(compartment|tenancy)\\.oc1\\..+", var.compartment_ocid))
    error_message = "compartment_ocid must be empty or a valid OCI compartment/tenancy OCID."
  }
}

variable "create_compartment" {
  description = "Whether to create a dedicated compartment for Quant Tree Turnover resources."
  type        = bool
  default     = false
}

variable "compartment_name" {
  description = "Name of the dedicated compartment when create_compartment=true."
  type        = string
  default     = "quant-tree-turnover"

  validation {
    condition     = can(regex("^[a-zA-Z0-9._-]{1,64}$", var.compartment_name))
    error_message = "compartment_name must be 1-64 alphanumeric, dot, underscore, or hyphen characters."
  }
}

variable "region" {
  description = "OCI home/deployment region."
  type        = string
  default     = "us-ashburn-1"
}

variable "oci_auth" {
  description = "OCI provider authentication mode (SecurityToken for CLI session token or ApiKey)."
  type        = string
  default     = "SecurityToken"

  validation {
    condition     = contains(["SecurityToken", "ApiKey", "InstancePrincipal"], var.oci_auth)
    error_message = "oci_auth must be SecurityToken, ApiKey, or InstancePrincipal."
  }
}

variable "oci_config_profile" {
  description = "Profile name in ~/.oci/config."
  type        = string
  default     = "compara-food"
}

variable "project_name" {
  description = "Short resource prefix."
  type        = string
  default     = "qtt"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,16}$", var.project_name))
    error_message = "project_name must be lowercase alphanumeric/hyphen (2-17 chars)."
  }
}

variable "environment" {
  description = "Deployment environment label."
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod."
  }
}

variable "availability_domain_index" {
  description = "Index of the Availability Domain within the region."
  type        = number
  default     = 0

  validation {
    condition     = var.availability_domain_index >= 0 && var.availability_domain_index <= 2
    error_message = "availability_domain_index must be between 0 and 2."
  }
}

variable "compute_shape" {
  description = "OCI Always Free compute shape."
  type        = string
  default     = "VM.Standard.A1.Flex"

  validation {
    condition     = contains(["VM.Standard.A1.Flex", "VM.Standard.E2.1.Micro"], var.compute_shape)
    error_message = "compute_shape must stay within OCI Always Free shapes: VM.Standard.A1.Flex or VM.Standard.E2.1.Micro."
  }
}

variable "a1_ocpus" {
  description = "OCPUs for VM.Standard.A1.Flex (Always Free cap: <= 4 OCPUs total)."
  type        = number
  default     = 2

  validation {
    condition     = var.a1_ocpus >= 1 && var.a1_ocpus <= 4
    error_message = "a1_ocpus must be between 1 and 4 to stay within OCI Always Free Ampere limits."
  }
}

variable "a1_memory_gb" {
  description = "RAM in GB for VM.Standard.A1.Flex (Always Free cap: <= 24 GB total)."
  type        = number
  default     = 12

  validation {
    condition     = var.a1_memory_gb >= 1 && var.a1_memory_gb <= 24
    error_message = "a1_memory_gb must be between 1 and 24 GB to stay within OCI Always Free Ampere limits."
  }
}

variable "boot_volume_size_gb" {
  description = "Boot volume size in GB (Always Free range: 50-100 GB per single-instance budget)."
  type        = number
  default     = 50

  validation {
    condition     = var.boot_volume_size_gb >= 50 && var.boot_volume_size_gb <= 100
    error_message = "boot_volume_size_gb must be between 50 and 100 GB."
  }
}

variable "data_volume_size_gb" {
  description = "Optional extra block volume size in GB (0 disables; max 100 GB within Always Free 200 GB total)."
  type        = number
  default     = 0

  validation {
    condition     = var.data_volume_size_gb == 0 || (var.data_volume_size_gb >= 50 && var.data_volume_size_gb <= 100)
    error_message = "data_volume_size_gb must be 0 (disabled) or between 50 and 100 GB."
  }
}

variable "ssh_allowed_cidr" {
  description = "Restricted /32 CIDR allowed to SSH (port 22). Never use 0.0.0.0/0."
  type        = string
  default     = "203.0.113.0/32"

  validation {
    condition     = can(cidrhost(var.ssh_allowed_cidr, 0)) && var.ssh_allowed_cidr != "0.0.0.0/0" && var.ssh_allowed_cidr != "::/0"
    error_message = "ssh_allowed_cidr must be a valid non-wildcard CIDR (e.g. your.ip.addr/32)."
  }
}

variable "ssh_public_key" {
  description = "SSH public key material installed on the compute instance."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^ssh-(ed25519|rsa|ecdsa) ", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be a valid OpenSSH public key."
  }
}

variable "app_port" {
  description = "Internal application HTTP port behind Caddy."
  type        = number
  default     = 8000

  validation {
    condition     = var.app_port >= 1024 && var.app_port <= 65535
    error_message = "app_port must be an unprivileged TCP port between 1024 and 65535."
  }
}

variable "enable_load_balancer" {
  description = "Optional OCI Always Free flexible Load Balancer (10 Mbps max)."
  type        = bool
  default     = false
}

variable "lb_max_bandwidth_mbps" {
  description = "Maximum bandwidth in Mbps for Always Free flexible Load Balancer (cap: 10 Mbps)."
  type        = number
  default     = 10

  validation {
    condition     = var.lb_max_bandwidth_mbps >= 10 && var.lb_max_bandwidth_mbps <= 10
    error_message = "OCI Always Free flexible Load Balancer must have lb_max_bandwidth_mbps <= 10 (10 Mbps)."
  }
}

variable "enable_autonomous_db" {
  description = "Optional OCI Always Free Autonomous Database (disabled by default; app uses SQLite WAL)."
  type        = bool
  default     = false
}

variable "adb_admin_password" {
  description = "ADMIN password when enable_autonomous_db=true (must be >= 16 chars if set)."
  type        = string
  default     = ""
  sensitive   = true

  validation {
    condition     = var.adb_admin_password == "" || length(var.adb_admin_password) >= 16
    error_message = "adb_admin_password must be empty (when disabled) or at least 16 characters."
  }
}

variable "backup_retention_days" {
  description = "Object Storage lifecycle retention in days for encrypted SQLite backups."
  type        = number
  default     = 30

  validation {
    condition     = var.backup_retention_days >= 7 && var.backup_retention_days <= 365
    error_message = "backup_retention_days must be between 7 and 365 days."
  }
}

variable "enable_service_gateway" {
  description = "Enable OCI Service Gateway (default false: Free Tier tenancies have a quota of 0 Service Gateways per VCN)."
  type        = bool
  default     = false
}
