#!/usr/bin/env bash
# Install sgpt + bughunter and write sgpt config for the chosen backend.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] && set -a && . ./.env && set +a
LLM_BACKEND="${LLM_BACKEND:-groq}"

python3 -m venv .venv
. .venv/bin/activate
pip install --upgrade pip
pip install "shell-gpt[litellm]" agentic-bug-hunter

mkdir -p ~/.config/shell_gpt/roles
cp roles/*.json ~/.config/shell_gpt/roles/

if [ "$LLM_BACKEND" = "ollama" ]; then
  command -v ollama >/dev/null && ollama pull "${OLLAMA_MODEL:-qwen2.5:7b}" || echo "Install Ollama first: https://ollama.com"
  cp configs/sgptrc.ollama.example ~/.config/shell_gpt/.sgptrc
  sed -i "s|__MODEL__|${OLLAMA_MODEL:-qwen2.5:7b}|" ~/.config/shell_gpt/.sgptrc
else
  [ -n "${GROQ_API_KEY:-}" ] || { echo "Set GROQ_API_KEY in .env"; exit 1; }
  cp configs/sgptrc.groq.example ~/.config/shell_gpt/.sgptrc
  sed -i "s|__KEY__|${GROQ_API_KEY}|; s|__MODEL__|${GROQ_MODEL:-llama-3.3-70b-versatile}|" ~/.config/shell_gpt/.sgptrc
fi
chmod 600 ~/.config/shell_gpt/.sgptrc

echo
echo "Smoke test:  sgpt 'say OK'"
echo "Bug Hunter:  bughunter setup   (choose the same provider)"
