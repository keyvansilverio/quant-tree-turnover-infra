#!/usr/bin/env bash
set -euo pipefail

# Client-side AES-256-CBC + PBKDF2 encrypted SQLite backup to OCI Object Storage.
# Intended to run on the OCI instance using Instance Principal auth (no long-lived API keys).

DB_PATH="${DB_PATH:-/opt/quant-tree-turnover/data/qtt_state.db}"
BUCKET_NAME="${BUCKET_NAME:-qtt-prod-backups}"
OCI_NAMESPACE="${OCI_NAMESPACE:-}"
OCI_AUTH="${OCI_AUTH:-instance_principal}"
BACKUP_PASSPHRASE="${BACKUP_PASSPHRASE:-}"

if [ -z "${BACKUP_PASSPHRASE}" ]; then
  echo "ERROR: BACKUP_PASSPHRASE environment variable must be set (min 24 chars)." >&2
  exit 1
fi

if [ "${#BACKUP_PASSPHRASE}" -lt 24 ]; then
  echo "ERROR: BACKUP_PASSPHRASE must be at least 24 characters." >&2
  exit 1
fi

if [ ! -f "${DB_PATH}" ]; then
  echo "ERROR: SQLite database not found at ${DB_PATH}" >&2
  exit 1
fi

for cmd in sqlite3 gzip openssl oci; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "ERROR: Required command '${cmd}' not found." >&2
    exit 1
  fi
done

if [ -z "${OCI_NAMESPACE}" ]; then
  OCI_NAMESPACE="$(oci os ns get --auth "${OCI_AUTH}" --query data --raw-output)"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
SNAP_FILE="${TMP_DIR}/qtt_state-${STAMP}.db"
GZ_FILE="${SNAP_FILE}.gz"
ENC_FILE="${GZ_FILE}.enc"
OBJECT_NAME="backups/qtt_state-${STAMP}.db.gz.enc"

echo "==> Creating consistent SQLite WAL snapshot..."
sqlite3 "${DB_PATH}" ".backup '${SNAP_FILE}'"

echo "==> Compressing and encrypting snapshot (AES-256-CBC + PBKDF2)..."
gzip -9 -c "${SNAP_FILE}" > "${GZ_FILE}"
export BACKUP_PASSPHRASE
openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt \
  -in "${GZ_FILE}" \
  -out "${ENC_FILE}" \
  -pass env:BACKUP_PASSPHRASE

if [ ! -s "${ENC_FILE}" ]; then
  echo "ERROR: Encrypted backup file is empty." >&2
  exit 1
fi

echo "==> Uploading ${OBJECT_NAME} to oci://${OCI_NAMESPACE}/${BUCKET_NAME}..."
oci os object put \
  --auth "${OCI_AUTH}" \
  --namespace "${OCI_NAMESPACE}" \
  --bucket-name "${BUCKET_NAME}" \
  --name "${OBJECT_NAME}" \
  --file "${ENC_FILE}" \
  --force >/dev/null

echo "Backup completed cleanly: ${OBJECT_NAME}"
