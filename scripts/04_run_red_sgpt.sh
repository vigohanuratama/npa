#!/usr/bin/env bash
# Red Team: sgpt-assisted manual testing. Commands are PRINTED, not executed. Review, then run by hand.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="evidence/red/sgpt-$(date +%Y%m%d-%H%M%S).md"
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8  # Windows: avoid cp1252 crash
# gpt-oss at temperature 0 (sgpt default) can spend all tokens reasoning and return an empty answer -> use 1
SGPT="${SGPT:-.venv/Scripts/sgpt}"; [ -x "$SGPT" ] || SGPT=.venv/bin/sgpt
T=http://127.0.0.1:3001

ask() {
  echo "## $1" | tee -a "$OUT"
  { "$SGPT" --temperature 1 --role redteam --no-interaction --no-md "$1" 2>>logs/sgpt-stderr.log || true; } | tee -a "$OUT"  # sgpt crashes after printing when no Windows console; output is complete
  echo | tee -a "$OUT"
}

ask "Plan a basic recon of $T (OWASP Juice Shop): list routes, headers, technologies."
ask "Suggest a safe curl test for SQL injection on the Juice Shop login API POST $T/rest/user/login (JSON body with email and password)."
ask "Suggest a safe test for DOM XSS on the Juice Shop search page $T/#/search?q=..."
ask "Check $T for missing security headers (CSP, HSTS, Referrer-Policy)."
ask "Check $T for exposed files or directory listing such as /ftp, and how a poison null byte (%2500) might bypass an extension check."
echo "Saved to $OUT. Execute commands manually and paste results next to each section."
