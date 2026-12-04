# Work Plan (2-4 members)

## Roles
| Role | Member | Responsibilities |
|---|---|---|
| Lab and LLM lead | | Docker targets, Ollama/Groq, sgpt + Bug Hunter install, troubleshooting |
| Red Team operator | | Bug Hunter runs, sgpt-assisted manual tests, evidence in `evidence/red/` |
| Blue Team engineer | | Log analysis, patches/hardening, retest, evidence in `evidence/blue/` |
| Documentation and video | | Report, findings register, screen recording, YouTube upload |

With 2 members: merge Lab+Red and Blue+Documentation. With 3: merge Documentation into any role.

## Timeline (adjust to your deadline)
| Phase | Goal | Done when |
|---|---|---|
| 0. Setup (Day 1) | One end-to-end smoke test | `sgpt 'say OK'` works; both targets reachable; `bughunter` runs once |
| 1. Round 1 attack | 4+ findings logged | `FINDINGS.csv` rows filled, evidence saved |
| 2. Blue Team | Detection + fixes | Patches applied, config diff saved |
| 3. Round 2 retest | Before/after proof | `06_retest.sh` output shows fixed status |
| 4. Report | All sections filled | Reviewed by everyone |
| 5. Video | 8-12 min, uploaded | Link works in a private window |
| Buffer | 20% of total time | Never record on the last day |

## Rules of the team
- Commit evidence as you go (screenshots, logs). Do not reconstruct afterwards.
- Record every AI prompt and response used (the scripts already save them).
- Note every time the AI was wrong; it is part of the evaluation section.
