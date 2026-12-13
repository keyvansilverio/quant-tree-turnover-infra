#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"

OCI_PROFILE="${OCI_PROFILE:-compara-food}"
OCI_AUTH="${OCI_AUTH:-SecurityToken}"
AUTO_APPROVE="${1:-}"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "ERROR: Required command '$1' not found in PATH." >&2
    exit 1
  fi
}

require_cmd terraform
require_cmd oci

if [ ! -f "${TF_DIR}/terraform.tfvars" ]; then
  echo "ERROR: ${TF_DIR}/terraform.tfvars not found." >&2
  echo "Copy terraform/terraform.tfvars.example to terraform/terraform.tfvars and fill in your OCIDs and SSH key." >&2
  exit 1
fi

echo "==> Checking OCI CLI authentication (profile=${OCI_PROFILE}, auth=${OCI_AUTH})..."
if [ "${OCI_AUTH}" = "SecurityToken" ]; then
  if ! oci iam region list --profile "${OCI_PROFILE}" --auth security_token >/dev/null 2>&1; then
    echo "ERROR: OCI session token for profile '${OCI_PROFILE}' is expired or missing." >&2
    echo "Run: oci session authenticate --profile-name ${OCI_PROFILE}" >&2
    exit 1
  fi
else
  if ! oci iam region list --profile "${OCI_PROFILE}" >/dev/null 2>&1; then
    echo "ERROR: OCI ApiKey authentication failed for profile '${OCI_PROFILE}'." >&2
    exit 1
  fi
fi

echo "==> Running Terraform init, fmt check, validate, and plan..."
terraform -chdir="${TF_DIR}" init -upgrade
terraform -chdir="${TF_DIR}" fmt -check -recursive
terraform -chdir="${TF_DIR}" validate
terraform -chdir="${TF_DIR}" plan -out=tfplan

if [ "${AUTO_APPROVE}" = "--apply" ]; then
  echo "==> Applying Terraform plan..."
  terraform -chdir="${TF_DIR}" apply tfplan
  rm -f "${TF_DIR}/tfplan"
else
  echo ""
  echo "Plan written to ${TF_DIR}/tfplan."
  echo "Review the plan above and run: terraform -chdir=\"${TF_DIR}\" apply tfplan"
  echo "Or re-run with: $0 --apply"
fi
