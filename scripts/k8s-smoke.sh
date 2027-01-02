#!/usr/bin/env bash
# Smoke test of the stack running in the kind cluster (see terraform/cluster).
# Usage: scripts/k8s-smoke.sh [site_url] [tickets_url]
set -euo pipefail

SITE="${1:-http://localhost:8080}"
TICKETS="${2:-http://localhost:8081}"
fail=0

check() {  # name, expected status, curl args...
  local name="$1" want="$2"; shift 2
  local got
  got="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$@" || true)"
  if [[ "$got" == "$want" ]]; then echo "ok   $name ($got)"; else echo "FAIL $name: got $got, wanted $want"; fail=1; fi
}

kubectl -n portfolio get pods -o wide
check "static site"            200 "$SITE/"
check "backend health via /api" 200 "$SITE/api/health"
check "contact rejects empty body" 422 -X POST -H 'Content-Type: application/json' -d '{}' "$SITE/api/contact"
check "ticket demo health"     200 "$TICKETS/health"
check "ticket demo page"       200 "$TICKETS/"

exit "$fail"
