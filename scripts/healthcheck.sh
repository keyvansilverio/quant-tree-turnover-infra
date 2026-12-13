#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${1:-http://127.0.0.1:8000}"

echo "==> Checking liveness: ${BASE_URL}/health/live"
curl -fsS --max-time 5 "${BASE_URL}/health/live"
echo ""

echo "==> Checking readiness: ${BASE_URL}/health/ready"
curl -fsS --max-time 5 "${BASE_URL}/health/ready"
echo ""

echo "==> Checking summary KPI endpoint: ${BASE_URL}/api/v1/summary"
curl -fsS --max-time 5 "${BASE_URL}/api/v1/summary"
echo ""

DOCS_CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "${BASE_URL}/docs")"
echo "==> /docs HTTP status: ${DOCS_CODE} (expected 404 in production)"

if command -v docker >/dev/null 2>&1; then
  echo "==> Docker container status:"
  docker ps --filter "name=qtt-" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" || true
fi
