#!/usr/bin/env bash
# Measure GET /api/v1/media/clips latency (run on cPanel Terminal).
# Usage: ./scripts/benchmark-clips-feed-http.sh [base_url]
set -euo pipefail

BASE="${1:-https://admin.spynigerianews.com}"
URL="${BASE}/api/v1/media/clips?per_page=20"

echo "=== Clips feed HTTP benchmark ==="
echo "URL: ${URL}"
echo ""

for label in "run1" "run2" "run3" "run4" "run5"; do
  curl -sS -o /dev/null -w "${label}: http_code=%{http_code} time_total=%{time_total}s size=%{size_download}\n" \
    -H "Accept: application/json" \
    "${URL}"
done

echo ""
echo "PHP limits (if php is in PATH):"
php -r 'echo "memory_limit=".ini_get("memory_limit")." max_execution_time=".ini_get("max_execution_time")."\n";' 2>/dev/null || true
