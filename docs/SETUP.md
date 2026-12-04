# Tutorial Setup Project — dari Nol sampai Siap Demo

Panduan ini buat anggota tim yang baru clone repo dan mau jalanin lab-nya di laptop sendiri (Windows).
Estimasi waktu: ±45–60 menit, paling lama nunggu `npm install` Juice Shop.

> **TL;DR:** Juice Shop jalan di `:3001` (kondisi rentan / *before*), proxy Blue Team di `:8081` (kondisi sudah di-harden / *after*), AI-nya sgpt + Bug Hunter pakai Groq.

---

## 0. Gambaran arsitektur

```
           ┌──────────────────────┐
 Browser / │  blue/proxy.js :8081 │  ← "after": helmet (CSP, HSTS, Referrer-Policy) + blok /ftp
 curl  ───►│  (Blue Team)         │──┐
   │       └──────────────────────┘  │
   │                                 ▼
   └──────────────────────────► Juice Shop :3001   ← "before": aplikasi rentan apa adanya
                                     ▲
 sgpt / bughunter ── prompt ──► Groq API (cloud) ── saran perintah ──► manusia review ──► dijalankan manual
```

Kenapa port 3001, bukan default 3000? Di laptop kita port 3000 sudah dipakai app lain. Biar seragam (script, naskah video, laporan semuanya pakai 3001), **kamu juga pakai 3001**.

---

## 1. Yang perlu di-install dulu

| Tool | Versi | Cek | Catatan |
|---|---|---|---|
| Git for Windows | terbaru | `git --version` | Sekalian dapat **Git Bash** — semua script `.sh` jalan di sini |
| Node.js | 22–26 | `node -v` | Juice Shop v20.5.0 minta Node 22–26 (kita pakai 24) |
| Python | ≥ 3.10 | `python --version` | Untuk sgpt + Bug Hunter |
| Microsoft Edge | bawaan Windows | — | Dipakai `blue/xss_check.js` (playwright-core, tanpa download browser) |
| Akun Groq | free | — | Bikin API key di https://console.groq.com |

Docker **tidak** dipakai (keputusan tim: disk nggak cukup). Abaikan `docker-compose.yml`.

---

## 2. Clone repo ini

```bash
cd /d/Kuliah
git clone <link-repo-private-kita> ai-redblue-lab
cd ai-redblue-lab
```

Struktur foldernya dianggap seperti ini (script ngandelin path relatif `../juice-shop`):

```
D:/Kuliah/
├── ai-redblue-lab/   ← repo ini
└── juice-shop/       ← target (langkah 3)
```

---

## 3. Pasang target: OWASP Juice Shop v20.5.0

```bash
cd /d/Kuliah
git clone --depth 1 --branch v20.5.0 https://github.com/juice-shop/juice-shop.git
cd juice-shop
npm install          # lama (build frontend Angular), sabar ±15–30 menit
```

Jalankan:

```bash
PORT=3001 npm start
```

Tunggu sampai muncul `Server listening on port 3001`, lalu buka http://127.0.0.1:3001.
Klik **Dismiss** di popup welcome dan **Me want it!** di banner cookie.

> ⚠️ **Jangan expose ke internet.** Juice Shop memang sengaja bolong. Akses cukup lewat `127.0.0.1`.

---

## 4. Pasang AI tools (sgpt + Bug Hunter)

Masih di Git Bash, dari folder repo:

```bash
cd /d/Kuliah/ai-redblue-lab
python -m venv .venv
.venv/Scripts/pip install "shell-gpt[litellm]" agentic-bug-hunter
```

> Script `scripts/02_setup_llm.sh` ditulis buat Linux (`.venv/bin`, `python3`). Di Windows lakukan manual seperti di bawah, lebih aman.

### 4.1 Isi `.env`

```bash
cp .env.example .env
```

Buka `.env`, isi `GROQ_API_KEY=gsk_...`. Model biarkan `openai/gpt-oss-20b`
(jangan `llama-3.3-70b-versatile`, kemungkinan sudah nggak masuk free tier).

**`.env` sudah ada di `.gitignore` — jangan pernah di-commit, jangan dibuka pas rekam layar.**

### 4.2 Config sgpt

Buat file `C:\Users\<nama-kamu>\.config\shell_gpt\.sgptrc`:

```ini
OPENAI_API_KEY=gsk_...isi_key_kamu...
API_BASE_URL=https://api.groq.com/openai/v1
DEFAULT_MODEL=openai/gpt-oss-20b
USE_LITELLM=false
DEFAULT_EXECUTE_SHELL_CMD=false
CACHE=false
REQUEST_TIMEOUT=60
```

Lalu copy role Red/Blue Team:

```bash
mkdir -p ~/.config/shell_gpt/roles
cp roles/*.json ~/.config/shell_gpt/roles/
```

### 4.3 Smoke test

Buka **PowerShell** (sgpt butuh console Windows asli, di Git Bash kadang crash setelah print):

```powershell
cd D:\Kuliah\ai-redblue-lab
$env:PYTHONUTF8=1; $env:PYTHONIOENCODING="utf-8"
.\.venv\Scripts\sgpt.exe --temperature 1 --no-md "say OK"
```

Kalau keluar `OK` → AI siap.

---

## 5. Pasang proxy Blue Team

```bash
cd /d/Kuliah/ai-redblue-lab/blue
npm install
node proxy.js        # → proxy http://127.0.0.1:8081 -> 127.0.0.1:3001
```

Juice Shop (langkah 3) harus sudah hidup, kalau nggak proxy balas `502 Upstream down`.

---

## 6. Cek semuanya jalan (1 menit)

Terminal baru, Git Bash:

```bash
cd /d/Kuliah/ai-redblue-lab
bash scripts/06_retest.sh
```

Hasil yang diharapkan:

```
=== Target: http://127.0.0.1:3001   → semua VULNERABLE
=== Target: http://127.0.0.1:8081   → F-002, F-003, F-004 FIXED; F-001 tetap VULNERABLE
```

F-001 tetap VULNERABLE di 8081 itu **benar** — SQL injection ada di kode aplikasi, proxy nggak bisa benerin query. Perbaikannya ada di `docs/REMEDIATION.md`.

Cek XSS pakai browser headless:

```bash
node blue/xss_check.js
```

Kalau dua-duanya sesuai, lab kamu sama persis dengan lab di laporan. 🎉

---

## 7. Layout terminal harian

| Tab | Shell | Perintah |
|---|---|---|
| T1 juice | Git Bash | `cd /d/Kuliah/juice-shop && PORT=3001 npm start` |
| T2 proxy | Git Bash | `cd /d/Kuliah/ai-redblue-lab && node blue/proxy.js` |
| T3 bash | Git Bash | curl, `scripts/*.sh` |
| T4 ai | PowerShell | sgpt (`$env:PYTHONUTF8=1` dulu) |

Langkah demo lengkap + narasi: `docs/VIDEO_SCRIPT.md`. Cerita & alasan di balik tiap efek: `docs/VIDEO_STORYBOARD.md`.

---

## 8. Troubleshooting (semua ini pernah kejadian)

| Gejala | Penyebab | Solusi |
|---|---|---|
| `UnicodeEncodeError` / `cp1252` dari sgpt | Encoding default Windows | `PYTHONUTF8=1` dan `PYTHONIOENCODING=utf-8` |
| sgpt balas kosong | gpt-oss di temperature 0 habisin token buat *reasoning* | Selalu pakai `--temperature 1` |
| sgpt kosong / error 429 | Rate limit Groq free (±8k token/menit) | Tunggu 60 detik, ulangi |
| Jawaban sgpt sama terus walau prompt diubah | Cache | `CACHE=false` di `.sgptrc` |
| Output sgpt berantakan simbol | Render markdown | Tambah `--no-md` |
| `bughunter hunt` gagal | Butuh Linux + tool Go (nuclei, httpx) | Di Windows cuma pakai `bughunter ... validate` |
| `EADDRINUSE :3001` | Instance lama masih jalan | PowerShell: `Get-NetTCPConnection -LocalPort 3001,8081 -State Listen \| % { Stop-Process -Id $_.OwningProcess -Force }` |
| Proxy `502 Upstream down` | Juice Shop belum hidup | Jalankan T1 dulu |
| Script error `logs/...: No such file` | Folder `logs/` hilang | `mkdir -p logs` |

---

## Aturan main (wajib)

- Target **hanya** `127.0.0.1:3001` dan `127.0.0.1:8081`. Jangan arahkan sgpt/bughunter ke host lain (UU ITE Pasal 30).
- Prompt ke Groq dikirim ke server di AS → jangan tempel data pribadi atau rahasia asli.
- Perintah dari AI **selalu** dibaca dulu, baru dijalankan manual. Jangan pernah auto-execute.
