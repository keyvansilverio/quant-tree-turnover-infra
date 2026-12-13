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

if [ "${SITE_ADDRESS}" = ":80" ]; then
  TRUSTED_HOSTS_VAL="${VM_IP},localhost,127.0.0.1,qtt-dashboard,dashboard"
  CORS_ORIGINS_VAL="http://${VM_IP}"
else
  TRUSTED_HOSTS_VAL="${SITE_ADDRESS},${VM_IP},localhost,127.0.0.1,qtt-dashboard,dashboard"
  CORS_ORIGINS_VAL="https://${SITE_ADDRESS}"
fi

echo "==> Waiting for cloud-init and Docker readiness on ${REMOTE_USER}@${VM_IP}..."
ssh "${SSH_OPTS[@]}" "${REMOTE_USER}@${VM_IP}" bash -s <<'WAIT_EOF'
set -euo pipefail
if command -v cloud-init >/dev/null 2>&1; then
  sudo cloud-init status --wait >/dev/null || true
fi
for _ in $(seq 1 30); do
  if command -v docker >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1 && [ -d /opt/quant-tree-turnover ]; then
    exit 0
  fi
  sleep 5
done
echo "ERROR: Docker or /opt/quant-tree-turnover not ready on remote host." >&2
exit 1
WAIT_EOF

echo "==> Syncing application source to ${REMOTE_USER}@${VM_IP}:${REMOTE_DIR}..."
rsync -az --delete \
  --exclude '.git' \
  --exclude '.venv' \
  --exclude '.env' \
  --exclude '/data/' \
  --exclude '/logs/' \
  --exclude '/artifacts/' \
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
QTT_BOT_MEMORY_LIMIT=${QTT_BOT_MEMORY_LIMIT:-768M}
QTT_API_TOKEN=\${API_TOKEN}
TRUSTED_HOSTS=${TRUSTED_HOSTS_VAL}
CORS_ALLOWED_ORIGINS=${CORS_ORIGINS_VAL}
ENVFILE
  chmod 0600 .env
fi

docker compose -f docker-compose.prod.yml up -d --build
EOF

echo "==> Running remote healthcheck (with retries)..."
for attempt in $(seq 1 12); do
  if "${SCRIPT_DIR}/healthcheck.sh" "http://${VM_IP}"; then
    exit 0
  fi
  echo "Healthcheck attempt ${attempt}/12 pending; retrying in 5s..."
  sleep 5
done
echo "ERROR: Remote healthcheck failed after 12 attempts." >&2
exit 1
