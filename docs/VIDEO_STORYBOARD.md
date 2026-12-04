# PoC Video Storyboard (target 8-12 min)

> **Usang** — dipakai sebelum keputusan no-Docker. Gunakan `docs/VIDEO_SCRIPT.md` (langkah, perintah, dan narasi sesuai setup sekarang).

Record the screen at 1080p with a visible terminal font size (16pt+). Blur API keys. Speed up waiting parts 4-8x.

| # | Time | Scene | Presenter | On screen |
|---|---|---|---|---|
| 1 | 0:00-0:45 | Intro: goal, team, scope/authorization statement | Doc/video | Title slide, scope slide |
| 2 | 0:45-1:45 | Lab architecture and tools | Lab lead | Diagram, `docker ps`, targets in browser |
| 3 | 1:45-2:45 | LLM backend: Ollama vs Groq, sgpt roles | Lab lead | `sgpt 'say OK'`, role JSON |
| 4 | 2:45-5:00 | Red Team Round 1: Bug Hunter run | Red | Terminal, findings list |
| 5 | 5:00-6:30 | Red Team: sgpt-assisted exploit of 1-2 findings (e.g. SQLi) | Red | Prompt -> suggested command -> reviewed -> run -> result |
| 6 | 6:30-8:00 | Blue Team: AI log analysis, detection of the attack | Blue | Log excerpt, AI analysis |
| 7 | 8:00-9:30 | Blue Team: patch applied (diff) | Blue | Code/config diff |
| 8 | 9:30-10:30 | Round 2 retest: same attack now fails | Red + Blue | `06_retest.sh` output, before/after |
| 9 | 10:30-11:30 | Evaluation of AI (true/false positives) and limitations | Doc/video | Results table |
| 10 | 11:30-12:00 | Conclusion, report link | Doc/video | Summary slide |

Checklist: every member speaks; show the before/after clearly; no real secrets or third-party hosts visible;
upload to YouTube (public or unlisted as the course requires) and test the link in a private window.
