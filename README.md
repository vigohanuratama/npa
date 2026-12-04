# AI-Assisted Red Team / Blue Team Lab

> **Mulai dari [docs/SETUP.md](docs/SETUP.md).** Setup sekarang: Juice Shop native di `:3001` + proxy Blue Team di `:8081`, tanpa Docker/DVWA. Bagian di bawah ini rencana awal (Docker) dan sudah tidak dipakai.

Proof-of-concept for automating offensive (Red) and defensive (Blue) security work with AI models,
against **intentionally vulnerable targets running on your own machine only**.

| Component | Role | Notes |
|---|---|---|
| [Shell GPT (`sgpt`)](https://github.com/ther1d/shell_gpt) | CLI assistant for both teams | Natural language -> shell commands, custom *roles* |
| [Agentic Bug Hunter](https://github.com/awarexone/Agentic-Bug-Hunter) | Red Team automation | recon -> hunt -> validate -> report |
| Ollama (local) or Groq (cloud free) | LLM backend | Ollama = private/local, Groq = faster, rate-limited |
| DVWA + OWASP Juice Shop | Targets | Docker, bound to `127.0.0.1` |

## Authorization and scope (read first)

- Only test the containers started by this repo (`127.0.0.1:8080` DVWA, `127.0.0.1:3000` Juice Shop).
- Never point `sgpt` or `bughunter` at any other host without written permission.
- Cloud LLMs (Groq) receive your prompts. Do not paste real secrets or personal data.
- Always run `sgpt` shell mode in confirm mode; review each command before executing it.

## Repo layout

```
ai-redblue-lab/
├── docker-compose.yml        # DVWA + Juice Shop (localhost only)
├── .env.example              # GROQ_API_KEY, model names
├── scripts/
│   ├── 00_check_prereqs.sh
│   ├── 01_setup_lab.sh
│   ├── 02_setup_llm.sh
│   ├── 03_run_red_bughunter.sh
│   ├── 04_run_red_sgpt.sh
│   ├── 05_blue_log_analysis.sh
│   └── 06_retest.sh
├── configs/                  # sgpt config examples (Groq / Ollama)
├── roles/                    # sgpt roles: redteam.json, blueteam.json
├── docs/
│   ├── WORKPLAN.md           # who does what, timeline
│   ├── REPORT_TEMPLATE.md    # final report skeleton
│   ├── FINDINGS.csv          # vulnerability register
│   └── VIDEO_STORYBOARD.md   # PoC video script
├── evidence/{red,blue,screenshots}/
└── logs/
```

## Quick start

```bash
cp .env.example .env            # fill in GROQ_API_KEY if using Groq
bash scripts/00_check_prereqs.sh
bash scripts/01_setup_lab.sh    # start targets
bash scripts/02_setup_llm.sh    # install sgpt + bughunter, configure backend
```

Then follow `docs/WORKPLAN.md`. Day 1 goal: one end-to-end run (target up -> LLM answers -> one finding logged).

## Workflow (the PoC story)

1. **Round 1 - Attack:** Red Team runs Bug Hunter and sgpt against the targets; logs go to `evidence/red/`.
2. **Detect and fix:** Blue Team analyses container/web logs with AI, patches or hardens, evidence in `evidence/blue/`.
3. **Round 2 - Retest:** `scripts/06_retest.sh` repeats the same checks; record before/after in `docs/FINDINGS.csv`.
4. **Report and video:** fill `docs/REPORT_TEMPLATE.md`, record using `docs/VIDEO_STORYBOARD.md`.

## Known risks to test early

- Bug Hunter targets internet-facing bug bounty scopes; confirm it accepts `http://127.0.0.1:3000` and adjust config if not.
- sgpt says it is not optimized for local models; if Ollama output is unstable, use Groq for sgpt and keep Ollama for Bug Hunter.
- Models around 14B need roughly 9 GB+ memory; use a 7-8B model on small laptops.
