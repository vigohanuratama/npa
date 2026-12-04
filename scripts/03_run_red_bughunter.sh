#!/usr/bin/env bash
# Red Team: Agentic Bug Hunter against the LOCAL lab targets only.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a
BH=.venv/Scripts/bughunter; [ -x "$BH" ] || BH=.venv/bin/bughunter
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8

TARGET="${1:-${JUICE_URL:-http://127.0.0.1:3001}}"
case "$TARGET" in
  http://127.0.0.1:*|http://localhost:*) ;;
  *) echo "Refusing: target must be a local lab address."; exit 1 ;;
esac

STAMP=$(date +%Y%m%d-%H%M%S)
OUT="evidence/red/bughunter-$STAMP"
mkdir -p "$OUT"
echo "Target: $TARGET" | tee "$OUT/run.log"
# If the tool rejects raw URLs/localhost, check `bughunter --help` and adapt the invocation here.
"$BH" --provider groq --model "${GROQ_MODEL:-openai/gpt-oss-20b}" --no-banner hunt "$TARGET" 2>&1 | tee -a "$OUT/run.log"
echo "Tool output is also stored under ~/.bughunter/ ; copy relevant reports into $OUT/"
