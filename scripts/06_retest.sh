#!/usr/bin/env bash
# Round 1 vs Round 2: run the same checks against Juice Shop directly (before) and via the blue proxy (after).
# Usage: bash scripts/06_retest.sh [target]   default: both http://127.0.0.1:3001 and http://127.0.0.1:8081
set -u
cd "$(dirname "$0")/.."
OUT="evidence/blue/retest-$(date +%Y%m%d-%H%M%S).log"

check() { # id, description, command that returns 0 if STILL vulnerable
  if bash -c "$3" >/dev/null 2>&1; then echo "$1 | VULNERABLE          | $2"; else echo "$1 | FIXED/NOT REPRODUCED | $2"; fi
}

run() {
  T=$1
  echo; echo "=== Target: $T"
  check F-001 "SQLi login bypass (' OR 1=1--) returns token" \
    "curl -s -X POST $T/rest/user/login -H 'Content-Type: application/json' -d '{\"email\":\"'\"'\"' OR 1=1--\",\"password\":\"x\"}' | grep -q '\"token\"'"
  check F-002 "No Content-Security-Policy (XSS not mitigated by CSP)" \
    "! curl -sI $T/ | grep -qi '^content-security-policy'"
  for h in content-security-policy strict-transport-security referrer-policy; do
    check F-003 "Header missing: $h" "! curl -sI $T/ | grep -qi '^$h'"
  done
  check F-004 "/ftp directory listing exposed" "curl -s $T/ftp | grep -q 'acquisitions.md'"
  check F-004 "/ftp null-byte bypass (%2500)" "curl -s -o /dev/null -w '%{http_code}' $T/ftp/package.json.bak%2500.md | grep -q 200"
}

{
  echo "Retest $(date -Is)"
  if [ $# -gt 0 ]; then run "$1"; else run http://127.0.0.1:3001; run http://127.0.0.1:8081; fi
} | tee "$OUT"
