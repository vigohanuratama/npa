# CLAUDE.md — AI Red Team / Blue Team PoC

Konteks untuk sesi Claude Code. Baca ini sebelum mulai. Bahasa: Indonesia + istilah teknis Inggris.

## Tentang tugas

Tugas kelompok UNSIA (Informatika), 2 orang. Mendokumentasikan **otomasi Red Team dan Blue Team menggunakan model AI**, dalam bentuk:
1. **Video PoC** (diunggah ke YouTube)
2. **Laporan detail** tahapan Red Team dan Blue Team, mencakup kerentanan + perbaikan

Tools yang dieksplorasi: **Shell GPT (sgpt)**, **Agentic Bug Hunter**, backend LLM **Groq (cloud free)** atau **Ollama (lokal)**. Target: aplikasi sengaja-rentan di localhost.

## Goal

- [x] Dapatkan temuan nyata dari 4 kerentanan (bukan teori)
- [ ] Round 1 (serang) → perbaikan → Round 2 (buktikan fix) untuk tiap temuan
- [x] Kumpulkan bukti (screenshot/log) ke `evidence/` (manual; bagian AI belum)
- [x] Isi `docs/FINDINGS.csv` lengkap dengan status before/after (kolom AI_Accuracy belum)
- [x] Susun laporan akhir dari `docs/REPORT_TEMPLATE.md` (draf: `docs/REPORT.md`)
- [ ] Rekam + unggah video (lihat `docs/VIDEO_STORYBOARD.md`)

## Keputusan yang sudah diambil (decision log)

- **Tanpa Docker.** Mesin dev kekurangan ruang disk untuk VM/Docker. Target dijalankan native.
- **Target: OWASP Juice Shop v20.5.0 saja, via Node.js** di `D:/Kuliah/juice-shop`, jalankan `PORT=3001 npm start` (port 3000 dipakai app lain). Proxy Blue Team: `node blue/proxy.js` → `127.0.0.1:8081`. Cek before/after: `bash scripts/06_retest.sh`, XSS: `node blue/xss_check.js`. DVWA tidak dipakai karena butuh stack PHP+MySQL (XAMPP).
- **Juice Shop mencakup keempat kategori OWASP** yang kita butuhkan, jadi struktur laporan tetap utuh.
- **Backend LLM: Groq** sebagai utama (lebih mulus dengan sgpt). Model: `openai/gpt-oss-20b` (hindari `llama-3.3-70b-versatile`, kemungkinan sudah keluar free tier). Ollama opsional untuk perbandingan.
- **sgpt dijalankan dengan `--no-interaction`** (perintah dicetak, direview, baru dijalankan manual). Jangan auto-execute.

## Empat temuan (semua di Juice Shop)

| ID | Kerentanan | OWASP 2021 → 2025 | CWE | Severity (estimasi) |
|----|-----------|-------------------|-----|---------------------|
| F-001 | SQL Injection (login bypass) | A03 → A05 Injection | CWE-89 | High |
| F-002 | Reflected/DOM XSS | A03 → A05 Injection | CWE-79 | Medium |
| F-003 | Security headers hilang (CSP, HSTS, Referrer-Policy) | A05 → A02 Misconfiguration | CWE-693 | Low |
| F-004 | Direktori `/ftp` terekspos | A01 Broken Access Control | CWE-548 | Medium |

Catatan: severity adalah estimasi (tidak ada skor resmi untuk skenario lab). Mapping OWASP 2025 sudah dicek; `/ftp` = A01 (bukan Misconfiguration).

## Cara uji tiap temuan (Round 1)

- **F-001 SQLi:** di form login, email `' OR 1=1--` / password apa saja → login sebagai admin (user pertama).
- **F-002 XSS:** gunakan kolom search dengan payload `<iframe src="javascript:alert(\`xss\`)">` → alert muncul.
- **F-003 headers:** `curl -sI http://localhost:3000` → catat tidak adanya `Content-Security-Policy`, `Strict-Transport-Security`, `Referrer-Policy`. **Ambil capture langsung dari instance sendiri**, jangan dari asumsi kode.
- **F-004 /ftp:** buka `http://localhost:3000/ftp` → directory listing muncul; buka `acquisitions.md`. Poison Null Byte (`%2500`) untuk file non-.md/.pdf (opsional, lebih sulit).

## Before/after (Round 2)

Juice Shop tidak punya slider seperti DVWA, jadi fix didemonstrasikan:
- **F-003 (paling mudah, live):** taruh mini reverse-proxy Node + `helmet` di depan Juice Shop → `curl -sI` ke proxy menunjukkan header muncul. Ini before/after nyata yang bisa di-screenshot.
- **F-001/F-002/F-004:** tunjukkan remediasi tingkat kode (prepared statement / parameterized query, output encoding + CSP, matikan directory listing + allow-list nama file + tolak null byte). Boleh sebagai cuplikan kode before/after, tidak harus rebuild live.

## Peran tool

- **Agentic Bug Hunter** → otomasi recon/hunt/validate/report. Mendukung localhost (scope auto-lock, probe `host:port`). Jalankan: `bughunter hunt http://localhost:3000`.
- **sgpt role `redteam`** → bantu susun perintah uji. role `blueteam` → analisis log + saran fix. File role: `roles/redteam.json`, `roles/blueteam.json`.

## Struktur project

```
ai-redblue-lab/
├── CLAUDE.md               # file ini
├── docker-compose.yml      # TIDAK dipakai (keputusan no-Docker)
├── .env.example            # GROQ_API_KEY, model
├── scripts/00..06          # setup, red, blue, retest (bash; perlu WSL/Git Bash di Windows)
├── roles/                  # redteam.json, blueteam.json
├── docs/                   # REPORT_TEMPLATE.md, FINDINGS.csv, WORKPLAN.md, VIDEO_STORYBOARD.md
└── evidence/{red,blue,screenshots}/
```

## Keamanan (jangan dilanggar)

- Hanya serang Juice Shop di `localhost` milik sendiri. Jangan arahkan tool ke host lain tanpa izin tertulis (UU ITE Pasal 30).
- Jangan ekspos target ke internet.
- Groq mengirim prompt ke cloud (server AS). Jangan tempel data pribadi/rahasia nyata ke prompt.

## Status deliverable

- Slides Canva: **sudah dibuat** (versi deck + versi business report).
- Laporan: template di `docs/REPORT_TEMPLATE.md`; panduan testing tersimpan sebagai dokumen project terpisah.
- Temuan nyata + bukti: **SELESAI** 2026-12-04 (manual + evaluasi AI: sgpt red/blue, Bug Hunter validate). Round 2 via `blue/proxy.js`. Remediasi: `docs/REMEDIATION.md`.
- Laporan: **DRAF** di `docs/REPORT.md` (isi nama anggota, link video, estimasi hemat waktu).
- Catatan Windows: sgpt butuh `PYTHONUTF8=1`, `--no-md`, `--temperature 1`, `CACHE=false`. `bughunter hunt`/`bughunter-agent` tidak jalan tanpa WSL distro + tool Go; hanya `validate` yang dipakai.
- Video: belum.

## Next steps (mulai dari sini di CLI)

1. Jalankan Juice Shop: `npm start` (prebuilt release) atau clone + `npm install` + `npm start`. Pastikan `localhost:3000` hidup.
2. Round 1: uji F-001..F-004, screenshot tiap bukti ke `evidence/red/` dan `evidence/screenshots/`.
3. Catat tiap temuan ke `docs/FINDINGS.csv` (ID, kategori, severity, path bukti).
4. Round 2: buat mini-proxy helmet untuk F-003, tunjukkan header before/after. Dokumentasikan remediasi kode untuk F-001/002/004.
5. Isi `docs/REPORT_TEMPLATE.md` dari FINDINGS.csv + bukti.
6. (Catatan jujur) Catat tiap kali AI salah / false positive — ini bahan bagian "Evaluasi Kinerja AI" di laporan.
