#!/usr/bin/env bash
# Check that required tools exist.
set -u
need() { command -v "$1" >/dev/null 2>&1 && echo "[ok]  $1" || { echo "[MISSING] $1"; MISSING=1; }; }
MISSING=0
need docker
need python3
need pip
need curl
need jq
docker compose version >/dev/null 2>&1 && echo "[ok]  docker compose" || { echo "[MISSING] docker compose"; MISSING=1; }
command -v ollama >/dev/null 2>&1 && echo "[ok]  ollama (optional)" || echo "[info] ollama not installed (fine if using Groq)"
python3 -c 'import sys; assert sys.version_info >= (3,10)' 2>/dev/null \
  && echo "[ok]  python >= 3.10" || { echo "[MISSING] python >= 3.10"; MISSING=1; }
exit $MISSING
