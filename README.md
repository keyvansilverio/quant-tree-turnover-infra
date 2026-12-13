# Quant Tree Turnover Infrastructure (`quant-tree-turnover-infra`)

[![Terraform >= 1.5](https://img.shields.io/badge/terraform-%3E%3D1.5-7B42BC.svg)](terraform/providers.tf)
[![OCI Always Free](https://img.shields.io/badge/OCI-Always%20Free%20%240.00%2Fmo-F80000.svg)](#always-free-resource-budget)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

> **100% Oracle Cloud Infrastructure (OCI) Always Free ($0.00/month)** Terraform IaC, hardened `cloud-init` bootstrap, encrypted Object Storage SQLite backups, and Checkov/Trivy CI security gates for **[quant-tree-turnover](https://github.com/keyvansilverio/quant-tree-turnover)**.

---

## Always Free Resource Budget ($0.00 / Month)

| Component | Configuration | OCI Always Free Allowance | Est. Cost |
| --- | --- | --- | --- |
| Compute | `VM.Standard.A1.Flex` (`2 OCPU`, `12 GB RAM`) or `VM.Standard.E2.1.Micro` | Up to `4 OCPUs` / `24 GB RAM` (A1.Flex) or `2` E2.1.Micro VMs | **$0.00** |
| Block / Boot Volume | `50 GB` boot volume (`0 GB` optional data volume by default) | Up to `200 GB` total block storage | **$0.00** |
| Networking | VCN (`10.20.0.0/16`), Internet Gateway, **Service Gateway** (NO NAT Gateway!) | Up to 2 VCNs + IGW + SGW + 10 TB egress/mo | **$0.00** |
| Object Storage | Private `NoPublicAccess` bucket + 30-day lifecycle expiry | `10 GB` Standard Object Storage | **$0.00** |
| Optional Load Balancer | Disabled by default (`enable_load_balancer = false`, 10–10 Mbps max) | 1 Flexible LB (`10 Mbps`) | **$0.00** |
| Optional Autonomous DB | Disabled by default (`enable_autonomous_db = false`, Always Free tier) | 2 Always Free ADBs (`20 GB` each) | **$0.00** |

> **Cost Guardrail:** `oci_core_nat_gateway` is strictly excluded (paid resource in OCI), and `terraform/variables.tf` enforces hard `validation` limits on `compute_shape`, `a1_ocpus`, `a1_memory_gb`, `boot_volume_size_gb`, `data_volume_size_gb`, and `lb_max_bandwidth_mbps`.

---

## Repository Layout

```text
quant-tree-turnover-infra/
├── terraform/
│   ├── providers.tf               # OCI provider (SecurityToken [compara-food] or ApiKey)
│   ├── variables.tf               # Strict Always Free validation blocks + /32 SSH default
│   ├── main.tf                    # Optional compartment, Dynamic Group + bucket-scoped IAM policy
│   ├── network.tf                 # VCN, IGW, Service Gateway, Security Lists & NSGs (NO NAT GW)
│   ├── compute.tf                 # Ubuntu 24.04 Minimal VM (aarch64/x86_64), IMDSv1 off, PV encrypt
│   ├── storage.tf                 # Private Object Storage backup bucket + 30-day lifecycle policy
│   ├── load_balancer.tf           # Optional Always Free 10 Mbps flexible Load Balancer
│   ├── database.tf                # Optional Always Free Autonomous DB (mTLS, private subnet)
│   ├── outputs.tf                 # Public/private IPs, VCN/instance OCIDs, backup bucket
│   └── terraform.tfvars.example   # Safe non-secret template
├── cloud-init/
│   └── bootstrap.yaml             # SSH hardening, unattended-upgrades, 2GB swap, iptables INPUT 5, Docker
├── scripts/
│   ├── provision-oci.sh           # Session check + terraform fmt/validate/plan/apply
│   ├── deploy-oci.sh              # Syncs app, generates .env, starts docker-compose.prod.yml
│   ├── backup-to-object-storage.sh# Atomic sqlite3 .backup + AES-256-CBC PBKDF2 + Instance Principal upload
│   ├── healthcheck.sh             # Verifies /health/live, /health/ready, /docs == 404
│   └── security-audit.sh          # Local Checkov, Trivy, Terraform fmt/validate, secret hygiene gate
└── .github/workflows/
    └── terraform-ci.yml           # SHA-pinned CI: fmt, validate, Checkov, Trivy
```

---

## Quick Start

1. **Authenticate OCI CLI session (`[compara-food]`):**
   ```bash
   oci session authenticate --profile-name compara-food
   ```
2. **Configure variables:**
   ```bash
   cp terraform/terraform.tfvars.example terraform/terraform.tfvars
   # Fill in tenancy_ocid, ssh_allowed_cidr (your.ip/32), and ssh_public_key
   ```
3. **Provision OCI Always Free infrastructure:**
   ```bash
   ./scripts/provision-oci.sh
   ./scripts/provision-oci.sh --apply
   ```
4. **Deploy `quant-tree-turnover` production stack (Caddy + Bot + Dashboard):**
   ```bash
   SITE_ADDRESS=yourdomain.com ./scripts/deploy-oci.sh
   ```

---

## Security Highlights

- **Network Least Privilege:** SSH (`22`) restricted to `var.ssh_allowed_cidr` (defaults to `203.0.113.0/32`, rejects `0.0.0.0/0`). No NAT Gateway. Explicit egress rules.
- **Compute Hardening:** Legacy IMDSv1 endpoints disabled (`are_legacy_imds_endpoints_disabled = true`), paravirtualized volume encryption in transit enabled, hardened `sshd_config.d/99-hardening.conf`, automatic security upgrades, and `iptables` rules inserted at `INPUT 5` before OCI Ubuntu's default `REJECT`.
- **IAM & Encrypted Backups:** Compute instance uses OCI Instance Principal inside a Dynamic Group scoped strictly to object creation/inspection/overwrite within the dedicated `NoPublicAccess` backup bucket. SQLite WAL snapshots are atomically backed up with `sqlite3 .backup` and encrypted client-side with `openssl enc -aes-256-cbc -pbkdf2 -iter 600000` before upload.
- **Checkov / Trivy Compliance:** All `.tf` resources and GitHub Actions workflows pass `terraform validate`, `checkov`, and `trivy config`. Paid OCI Vault KMS CMK checks (`CKV_OCI_3`, `CKV_OCI_9`) carry documented Always Free exemptions compensated by Oracle-managed encryption and client-side AES-256-CBC PBKDF2 backup encryption.
