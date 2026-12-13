#!/usr/bin/env bash
set -euo pipefail

STRICT=0
for arg in "$@"; do
  case "$arg" in
    --strict) STRICT=1 ;;
    -h|--help)
      echo "Usage: $0 [--strict]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

require_or_skip() {
  local tool_name="$1"
  if ! command -v "$tool_name" >/dev/null 2>&1; then
    if [[ "$STRICT" -eq 1 ]]; then
      echo "ERROR: Required tool '$tool_name' not found in --strict mode." >&2
      exit 1
    fi
    echo "WARN: '$tool_name' not found, skipping."
    return 1
  fi
  return 0
}

echo "[1/5] Checking git tracked files for secret hygiene..."
TRACKED_FILES="$(git ls-files)"
if echo "$TRACKED_FILES" | grep -E '(^|/)\.env($|\.)' | grep -vE '\.env\.example$' >/dev/null 2>&1; then
  echo "ERROR: Environment secret file tracked in git!" >&2
  exit 1
fi
if echo "$TRACKED_FILES" | grep -E '\.(pem|key|p12|pfx|tfvars|tfstate|tfstate\.backup)$' >/dev/null 2>&1; then
  echo "ERROR: Sensitive key/tfvars/tfstate file tracked in git!" >&2
  exit 1
fi

SECRET_REGEX='(-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,})'
while IFS= read -r file; do
  [[ -f "$file" ]] || continue
  [[ "$file" == "scripts/security-audit.sh" ]] && continue
  if grep -En "$SECRET_REGEX" "$file" >/dev/null 2>&1; then
    echo "ERROR: Potential hardcoded secret detected in tracked file: $file" >&2
    exit 1
  fi
done <<< "$TRACKED_FILES"
echo "  OK: No tracked secret files or secret patterns found."

echo "[2/5] Running terraform fmt -check -recursive..."
if require_or_skip "terraform"; then
  terraform fmt -check -recursive terraform
fi

echo "[3/5] Running terraform validate..."
if require_or_skip "terraform"; then
  (
    cd terraform
    terraform init -backend=false -input=false >/dev/null
    terraform validate
  )
fi

echo "[4/5] Running checkov IaC scan..."
if require_or_skip "checkov"; then
  checkov -d terraform --quiet
fi

echo "[5/5] Running trivy config scan..."
if require_or_skip "trivy"; then
  if [[ "$STRICT" -eq 1 ]]; then
    trivy config . --exit-code 1
  else
    trivy config . --severity HIGH,CRITICAL --exit-code 1
  fi
fi

echo "PASS: quant-tree-turnover-infra security audit completed cleanly."
