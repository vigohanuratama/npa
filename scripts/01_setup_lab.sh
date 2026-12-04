#!/usr/bin/env bash
# Start DVWA + Juice Shop on localhost only.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p logs/dvwa
docker compose up -d dvwa juiceshop
echo "Waiting for targets..."
for url in http://127.0.0.1:8080 http://127.0.0.1:3000; do
  for i in $(seq 1 30); do
    curl -s -o /dev/null "$url" && { echo "[up] $url"; break; }
    sleep 2
  done
done
cat <<'EOF'

DVWA:       http://127.0.0.1:8080   (default login admin / password; open /setup.php and click "Create / Reset Database")
Juice Shop: http://127.0.0.1:3000
Set DVWA security level (DVWA Security page) to "low" for Round 1, record it in the report.
EOF
