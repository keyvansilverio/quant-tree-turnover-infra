#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_DIR="${REPO_ROOT}/terraform"

APP_LOCAL_DIR="${APP_LOCAL_DIR:-${REPO_ROOT}/../quant-tree-turnover}"
REMOTE_USER="${REMOTE_USER:-ubuntu}"
REMOTE_DIR="/opt/quant-tree-turnover"
SITE_ADDRESS="${SITE_ADDRESS:-:80}"

if [ -z "${VM_IP:-}" ]; then
  if command -v terraform >/dev/null 2>&1 && [ -f "${TF_DIR}/terraform.tfstate" ]; then
    VM_IP="$(terraform -chdir="${TF_DIR}" output -raw instance_public_ip)"
  fi
fi

if [ -z "${VM_IP:-}" ]; then
  echo "ERROR: Set VM_IP=<public-ip> or run after terraform apply." >&2
  exit 1
fi

if [ ! -d "${APP_LOCAL_DIR}" ]; then
  echo "ERROR: Application directory not found at ${APP_LOCAL_DIR}" >&2
  exit 1
fi

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)

echo "==> Syncing application source to ${REMOTE_USER}@${VM_IP}:${REMOTE_DIR}..."
rsync -az --delete \
  --exclude '.git' \
  --exclude '.venv' \
  --exclude '.env' \
  --exclude 'data/' \
  --exclude 'logs/' \
  --exclude 'artifacts/' \
  --exclude '*.db*' \
  --exclude '__pycache__/' \
  "${APP_LOCAL_DIR}/" "${REMOTE_USER}@${VM_IP}:${REMOTE_DIR}/"

echo "==> Configuring production .env and starting docker-compose.prod.yml..."
ssh "${SSH_OPTS[@]}" "${REMOTE_USER}@${VM_IP}" bash -s <<EOF
set -euo pipefail
cd "${REMOTE_DIR}"

if [ ! -f .env ]; then
  API_TOKEN="\$(openssl rand -hex 32)"
  cat > .env <<ENVFILE
APP_ENV=production
ENABLE_API_DOCS=false
SITE_ADDRESS=${SITE_ADDRESS}
QTT_MODE=paper
QTT_FEED_MODE=simulated
QTT_INITIAL_CAPITAL=10000
QTT_EVALS_PER_HOUR=120
QTT_API_TOKEN=\${API_TOKEN}
TRUSTED_HOSTS=${SITE_ADDRESS},localhost,127.0.0.1,qtt-dashboard,dashboard
CORS_ALLOWED_ORIGINS=https://${SITE_ADDRESS}
ENVFILE
  chmod 0600 .env
fi

docker compose -f docker-compose.prod.yml up -d --build
EOF

echo "==> Running remote healthcheck..."
"${SCRIPT_DIR}/healthcheck.sh" "http://${VM_IP}"
