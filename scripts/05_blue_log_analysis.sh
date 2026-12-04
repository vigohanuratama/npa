#!/usr/bin/env bash
# Blue Team: ask the AI to analyse the Juice Shop access log (lab data only — it is sent to Groq).
# Usage: bash scripts/05_blue_log_analysis.sh [access.log ...]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="evidence/blue/log-analysis-$(date +%Y%m%d-%H%M%S).md"
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8  # Windows: avoid cp1252 crash
# gpt-oss at temperature 0 (sgpt default) can spend all tokens reasoning and return an empty answer -> use 1
SGPT="${SGPT:-.venv/Scripts/sgpt}"; [ -x "$SGPT" ] || SGPT=.venv/bin/sgpt
[ $# -gt 0 ] || set -- ../juice-shop/logs/access.log.*

# Compress: drop static assets, collapse to "count method path status user-agent".
# Groq free tier is ~8k tokens/min, so the raw log is too big.
SUMMARY=$(cat "$@" | grep -vE '\.(js|css|png|jpg|svg|woff2?|ico|map|ttf)[ ?]' \
  | awk -F'"' '{split($3,b," "); ua=$6; sub(/ .*/,"",ua); if ($6 ~ /Headless/) ua=ua"(headless)"; print $2, b[1], ua}' \
  | sort | uniq -c | sort -rn | head -n 80)
echo "$SUMMARY" > "${OUT%.md}.input.txt"   # what the AI actually saw, for the report

{ echo "$SUMMARY" | "$SGPT" --temperature 1 --role blueteam --no-interaction --no-md   \
    "Above: an access log summary (count, request line, status, user-agent) from a lab OWASP Juice Shop. Identify suspicious requests: likely attack type, OWASP category, a detection rule, and a remediation for each. Separate normal app traffic from attacks. Also state what attacks this log CANNOT reveal." \
    2>"logs/sgpt-stderr.log" || true; } | tee "$OUT"  # sgpt crashes after printing when no Windows console; output is complete
[ -s "$OUT" ] || { echo "Empty response — see logs/sgpt-stderr.log (rate limit?)"; grep -m1 -iE 'error' logs/sgpt-stderr.log || true; }
echo "Saved to $OUT"
