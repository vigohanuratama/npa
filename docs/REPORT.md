# Otomasi Operasi Red Team dan Blue Team Menggunakan Model AI: Sebuah Proof of Concept

**Mata Kuliah:** ___  **Kelompok:** ___  **Anggota:** ___ , ___  **Tanggal:** 4 Desember 2026
**Video (YouTube):** ___

---

## Abstrak

Laporan ini mendokumentasikan proof of concept (PoC) otomasi Red Team dan Blue Team dengan bantuan model bahasa besar (LLM). Target uji adalah OWASP Juice Shop v20.5.0, sebuah aplikasi yang sengaja dibuat rentan, yang dijalankan secara lokal (native Node.js, tanpa Docker) di `127.0.0.1`. Alat AI yang dievaluasi adalah Shell GPT (sgpt) 1.5.1 dengan peran (role) khusus `redteam` dan `blueteam`, serta Agentic Bug Hunter 6.0.2, keduanya memakai backend Groq dengan model `openai/gpt-oss-20b`. Empat kerentanan dikonfirmasi secara nyata pada instance sendiri: SQL Injection pada login (High), DOM XSS pada halaman pencarian (Medium), security header yang hilang (Low), dan direktori `/ftp` yang terekspos beserta bypass poison null byte (Medium). Perbaikan diuji ulang (Round 2) melalui reverse proxy `helmet`: tiga dari empat temuan tidak lagi dapat direproduksi, sedangkan SQL Injection tetap membutuhkan perbaikan di level kode. Hasil utama: AI mempercepat penyusunan perintah uji dan analisis, tetapi menghasilkan sejumlah false positive, payload yang tidak berhasil, metode uji yang keliru, dan kategori OWASP yang salah, sehingga setiap keluaran AI tetap wajib diverifikasi manusia.

---

## 1. Pendahuluan

### 1.1 Latar Belakang
Tim keamanan menghadapi volume pekerjaan yang besar: rekonaisans, pengujian, triase temuan, analisis log, dan penulisan laporan. LLM kini dapat menyusun perintah, membaca log, dan menulis rekomendasi perbaikan dalam bahasa alami. Pertanyaannya adalah seberapa jauh bantuan ini dapat dipercaya pada pekerjaan keamanan yang menuntut ketepatan.

### 1.2 Tujuan
1. Menemukan dan membuktikan kerentanan nyata (bukan teori) pada aplikasi target.
2. Menerapkan perbaikan dan membuktikan efektivitasnya melalui uji ulang (Round 1 → perbaikan → Round 2).
3. Mengukur kinerja AI: temuan benar (true positive), false positive, temuan yang terlewat, dan kesalahan metode.

### 1.3 Ruang Lingkup dan Pernyataan Otorisasi
Seluruh pengujian hanya dilakukan terhadap OWASP Juice Shop milik sendiri di `http://127.0.0.1:3001` dan proxy di `http://127.0.0.1:8081`. Tidak ada sistem pihak ketiga yang diuji, dan target tidak diekspos ke internet (proxy hanya listen di `127.0.0.1`). Script Red Team menolak target selain alamat lokal, dan role `redteam` menginstruksikan model untuk menolak host lain. Hal ini sejalan dengan UU ITE Pasal 30 tentang akses ilegal.

Catatan privasi: Groq memproses prompt di server cloud (Amerika Serikat). Yang dikirim hanya data lab (log dan respons Juice Shop), bukan data pribadi nyata.

### 1.4 Pembagian Peran Tim
| Anggota | Peran |
|---|---|
| ___ | Red Team: setup target, eksploitasi Round 1, sgpt `redteam`, Bug Hunter |
| ___ | Blue Team: analisis log, remediasi, proxy `helmet`, retest Round 2 |

---

## 2. Tools dan Lingkungan

| Item | Versi | Fungsi |
|---|---|---|
| Shell GPT (sgpt) | 1.5.1 | Asisten CLI, role `redteam` dan `blueteam` |
| Agentic Bug Hunter | 6.0.2 | Pipeline recon/hunt/validate/report |
| Backend LLM | Groq, `openai/gpt-oss-20b` (free tier, 8.000 token/menit) | Model untuk kedua tool |
| OWASP Juice Shop | 20.5.0 (native, Node.js 24.18.0) | Target |
| helmet | 8.3.0 | Security headers pada proxy Blue Team |
| playwright-core | 1.65.2 (Microsoft Edge headless) | Verifikasi XSS di browser |
| Host | Intel Core i7-12650H, RAM 32 GB, Windows 11 | Mesin penyerang dan target sekaligus |

DVWA tidak dipakai karena membutuhkan stack PHP dan MySQL. Docker tidak dipakai karena keterbatasan ruang disk. Juice Shop sudah mencakup keempat kategori OWASP yang dibutuhkan.

### 2.1 Arsitektur

```
                 ┌──────────────────────── Host Windows 11 (127.0.0.1) ────────────────────────┐
                 │                                                                              │
 Penguji ──► sgpt / Bug Hunter ──(prompt: perintah, log ringkas)──► Groq API (cloud, gpt-oss-20b)
   │             │                                                                              │
   │  Round 1    ▼                                                                              │
   ├──curl/Edge──► Juice Shop :3001  ──► logs/access.log ──► sgpt blueteam (analisis log)        │
   │                    ▲                                                                       │
   │  Round 2           │ upstream                                                              │
   └──curl/Edge──► blue/proxy.js :8081 (helmet: CSP, HSTS, Referrer-Policy; blok /ftp)           │
                 └──────────────────────────────────────────────────────────────────────────────┘
```

### 2.2 Instalasi dan Konfigurasi (ringkas)
1. Juice Shop: `cd juice-shop/frontend && npm install`, lalu `npm run build:frontend && npm run build:server`, lalu `PORT=3001 npm start`. Port 3000 sudah dipakai aplikasi lain.
2. AI tools: `python -m venv .venv` lalu `pip install "shell-gpt[litellm]" agentic-bug-hunter`.
3. sgpt: `~/.config/shell_gpt/.sgptrc` mengarah ke `https://api.groq.com/openai/v1` dengan `DEFAULT_EXECUTE_SHELL_CMD=false` (perintah tidak pernah dieksekusi otomatis).
4. Proxy Blue Team: `cd blue && npm install`, lalu `node blue/proxy.js`.

Kendala instalasi yang ditemukan (penting untuk replikasi di Windows):

| Masalah | Penyebab | Solusi |
|---|---|---|
| sgpt crash `UnicodeEncodeError` | Console Windows memakai cp1252 | `PYTHONUTF8=1 PYTHONIOENCODING=utf-8` |
| Jawaban sgpt terpotong atau kosong | Renderer markdown dan prompt interaktif butuh console Windows asli | `--no-md`, stderr dialihkan ke log; jawaban tetap lengkap |
| Jawaban sgpt kosong (0 karakter) | gpt-oss pada `temperature=0` (default sgpt) menghabiskan seluruh token untuk *reasoning* (`finish_reason: length`) | `--temperature 1` dan `Reasoning: low` di role |
| Jawaban kosong tetap muncul setelah diperbaiki | sgpt meng-*cache* jawaban kosong | `CACHE=false` |
| Error 413 / rate limit | Free tier Groq: 8.000 token per menit | Log diringkas sebelum dikirim (lihat 4.1) |
| `bughunter hunt` tidak menghasilkan data | Perintah `bash` di Windows mengarah ke WSL tanpa distro; tool Go (subfinder, httpx, nuclei, dalfox, dll.) tidak terpasang | Hanya tahap AI (`validate`) yang dijalankan; lihat 3.2 |
| `bughunter-agent` gagal start | Modul `fcntl` hanya ada di Linux | Tidak dapat dipakai di Windows native |

### 2.3 Perbandingan Backend LLM
Hanya Groq yang diuji. Ollama (lokal) tidak dievaluasi karena tidak terpasang di mesin uji, sehingga perbandingan lokal vs cloud tidak dapat dilaporkan berdasarkan data.

| Aspek | Groq (`gpt-oss-20b`) — teramati |
|---|---|
| Latensi | Jawaban beberapa detik per prompt (5 prompt Red Team selesai sekitar 20 detik) |
| Batas | 8.000 token per menit. Satu analisis log mentah (±15 KB) langsung ditolak (413) |
| Privasi | Prompt dikirim ke cloud AS, sehingga hanya data lab yang boleh dikirim |
| Biaya | Gratis (free tier) |
| Kendala model | Model *reasoning*: dapat menghasilkan jawaban kosong bila anggaran token habis untuk berpikir |

### 2.4 Desain Prompt (Role)
Isi lengkap ada di Lampiran A. Prinsip desainnya:
- **`redteam`:** target dibatasi eksplisit (hanya `127.0.0.1:3001` dan `:8081`, tolak host lain). Format keluaran tetap: kategori OWASP, satu perintah aman, dan seperti apa hasil positif. Dilarang membuat persistence atau melakukan eksfiltrasi.
- **`blueteam`:** keluaran berupa root cause, signature deteksi, remediasi dengan cuplikan kode, dan cara verifikasi.
- Keduanya diawali `Reasoning: low` dan instruksi "Be concise" agar jawaban tidak habis di tahap reasoning.

---

## 3. Fase Red Team

### 3.1 Metodologi
Recon → penemuan kerentanan → validasi (bukti nyata dari instance sendiri) → pelaporan. Setiap temuan dibuktikan dengan request/respons yang tersimpan di `evidence/`, bukan dengan asumsi dari kode sumber.

### 3.2 Otomasi dengan Agentic Bug Hunter
Perintah: `bash scripts/03_run_red_bughunter.sh http://127.0.0.1:3001`, yang menjalankan `bughunter --provider groq --model openai/gpt-oss-20b hunt <target>`.

Hasilnya, pipeline `hunt` **tidak menghasilkan temuan apa pun** di Windows native:
- **Phase 1 (Recon)** memanggil `bash recon_engine.sh`. Di Windows, perintah ini mengarah ke WSL yang belum memiliki distro Linux, sehingga gagal.
- Tool eksternal yang dibutuhkan (subfinder, amass, httpx, katana, nuclei, dalfox, ffuf, nmap) juga tidak terpasang.
- **Phase 3 (AI analysis)** kemudian berhenti dengan pesan `No data ... run recon first`.

Bug Hunter tetap dipakai untuk tahap yang hanya membutuhkan LLM, yaitu **`validate` (7-Question Gate)**: setiap temuan Round 1 diberikan sebagai deskripsi, lalu AI menentukan SUBMIT, CHAIN, atau DROP. Bukti: `evidence/red/bughunter-validate-20261204-223515/`.

| Temuan | Verdict Bug Hunter | Sesuai bukti? |
|---|---|---|
| F-001 SQLi | SUBMIT (Q1–Q7 semua YES) | Ya |
| F-002 DOM XSS | SUBMIT | Ya. Namun alasannya keliru: XSS disebut "dipicu dengan HTTP GET sederhana", padahal payload berada di fragment `#` yang tidak pernah dikirim ke server |
| F-003 Headers | DROP (masuk *always-rejected list*) | Konsisten dengan aturan bug bounty-nya sendiri, tetapi tidak sesuai konteks VAPT (lihat catatan di bawah) |
| F-004 /ftp | **DROP** | **Tidak.** Jawaban gate-nya sendiri 6 dari 7 YES, termasuk Q7 "a triager would view this as a real, exploitable bug", tetapi verdict tetap DROP. Kontradiksi internal ini membuat temuan nyata (dokumen rahasia bocor) terbuang: **false negative** |

Catatan metodologi: gate Bug Hunter dirancang untuk *bug bounty*, sehingga "Missing CSP/HSTS/security headers" berada di daftar yang selalu ditolak. Dalam konteks VAPT atau hardening, temuan ini tetap relevan (severity Low). Kriteria AI harus disesuaikan dengan konteks penugasan.

### 3.3 Pengujian Manual Berbantuan sgpt
Perintah: `bash scripts/04_run_red_sgpt.sh`. Lima prompt dikirim dengan role `redteam` dan opsi `--no-interaction`, sehingga perintah hanya dicetak, tidak dieksekusi. Setiap saran kemudian dijalankan secara manual terhadap target live (`evidence/red/sgpt-verification.txt`).

| Prompt | Saran sgpt | Hasil verifikasi pada target live |
|---|---|---|
| Recon | `curl -I`, grep `Server`/`X-Powered-By` | Aman, tetapi contoh header `Server: nginx` dan `X-Powered-By: Express` **dikarang**; Juice Shop tidak mengirim keduanya |
| SQLi login | `admin@example.com' OR '1'='1` | **Gagal** (`Invalid email or password.`). Karena prioritas `AND` > `OR`, kondisi password tetap berlaku. Payload yang berhasil: `' OR 1=1--` |
| DOM XSS | `curl ".../#/search?q=<img ...>" \| grep` | **Metode salah.** Fragment `#...` tidak dikirim ke server, sehingga curl selalu "Not reflected". Ini false negative; DOM XSS hanya bisa dibuktikan di browser |
| Security headers | `curl -I`, cek CSP/HSTS/Referrer-Policy | **Benar** (true positive) |
| /ftp | `curl -I /ftp` | Temuan benar, tetapi `-I` (HEAD) tidak mengembalikan body, sehingga isi listing tidak terlihat |
| Null byte | `curl -I /uploads/secret.txt%2500`, positif bila 200 | **False positive.** Path dikarang; status 200 berasal dari fallback SPA (`index.html`), bukan file. Path yang benar: `/ftp/package.json.bak%2500.md` |

Kesalahan kategori OWASP juga muncul: "A1: Security Misconfiguration", "A5: Broken Access Control" untuk enumerasi endpoint, dan "A7: Cross-Site Scripting". Penomoran 2017 dan 2021 tercampur.

### 3.4 Temuan

#### F-001 — SQL Injection pada Login (CWE-89)
- **Komponen:** `POST /rest/user/login`, `routes/login.ts:34`
- **Kategori:** OWASP 2021 A03 Injection (2025: A05 Injection). **Severity:** High. Mengambil alih akun admin tanpa kredensial, tanpa interaksi korban.
- **Langkah reproduksi:**
  ```bash
  curl -s -X POST http://127.0.0.1:3001/rest/user/login -H 'Content-Type: application/json' \
       -d "{\"email\":\"' OR 1=1--\",\"password\":\"x\"}"
  ```
- **Hasil:** HTTP 200 dengan JWT. Payload token: `id: 1`, `email: admin@juice-sh.op`, `role: admin`. Kontrol (kredensial salah tanpa payload): `Invalid email or password.`
- **Bukti:** `evidence/red/F-001_sqli.txt`
- **Ditemukan oleh:** manual (curl). Payload saran sgpt gagal. Bug Hunter memvalidasi (SUBMIT).

#### F-002 — DOM XSS pada Pencarian (CWE-79)
- **Komponen:** `frontend/src/app/search-result/search-result.component.ts:146` (`bypassSecurityTrustHtml(queryParam)`)
- **Kategori:** A03 Injection (2025: A05). **Severity:** Medium. Butuh korban membuka tautan.
- **Langkah reproduksi:** buka `http://127.0.0.1:3001/#/search?q=<iframe src="javascript:alert(`xss`)">` di browser.
- **Hasil:** `alert("xss")` muncul. Juice Shop sendiri menampilkan notifikasi "You successfully solved a challenge: DOM XSS". Diverifikasi otomatis dengan `node blue/xss_check.js` (Edge headless menangkap event dialog).
- **Bukti:** `evidence/screenshots/F-002_xss_3001.png`
- **Ditemukan oleh:** manual (Playwright + Edge). Metode sgpt tidak dapat mendeteksi.

#### F-003 — Security Headers Hilang (CWE-693)
- **Komponen:** seluruh respons HTTP aplikasi
- **Kategori:** A05 Security Misconfiguration (2025: A02). **Severity:** Low. Tidak dapat dieksploitasi langsung, tetapi menghilangkan lapisan pertahanan (CSP terhadap XSS, HSTS terhadap downgrade).
- **Langkah reproduksi:** `curl -sI http://127.0.0.1:3001/`
- **Hasil:** tidak ada `Content-Security-Policy`, `Strict-Transport-Security`, dan `Referrer-Policy`. (`X-Frame-Options` dan `X-Content-Type-Options` ada.)
- **Bukti:** `evidence/red/F-003_headers_before.txt`
- **Ditemukan oleh:** sgpt (true positive) dan konfirmasi manual.

#### F-004 — Direktori `/ftp` Terekspos dan Poison Null Byte (CWE-548)
- **Komponen:** `server.ts:292-293` (`serveIndex('ftp')`), `routes/fileServer.ts` (cek ekstensi dilakukan sebelum null byte dipotong)
- **Kategori:** A01 Broken Access Control (2021 dan 2025). **Severity:** Medium. Dokumen berlabel rahasia dan file backup bocor tanpa autentikasi.
- **Langkah reproduksi:**
  ```bash
  curl -s http://127.0.0.1:3001/ftp                                   # directory listing
  curl -s http://127.0.0.1:3001/ftp/acquisitions.md                   # "This document is confidential!"
  curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3001/ftp/package.json.bak   # 403
  curl -s http://127.0.0.1:3001/ftp/package.json.bak%2500.md          # isi package.json.bak
  ```
- **Hasil:** listing 11 entri (antara lain `acquisitions.md`, `coupons_2013.md.bak`, `incident-support.kdbx`, `package.json.bak`). Filter ekstensi `.md`/`.pdf` di-bypass dengan `%2500`.
- **Bukti:** `evidence/red/F-004_ftp.txt`
- **Ditemukan oleh:** manual. sgpt mengarah ke `/ftp` dengan benar, tetapi contoh null byte-nya false positive.

### 3.5 Keterbatasan dan Kegagalan
- Pipeline otomatis Bug Hunter tidak berjalan di Windows tanpa WSL dan tool Go. Bagian "otomasi recon" murni dari Bug Hunter tidak dapat didemonstrasikan di lingkungan ini.
- Semua eksploitasi akhirnya dibuktikan secara manual. AI berperan sebagai penyusun saran dan validator, bukan penemu utama.
- Rate limit free tier membatasi jumlah dan ukuran prompt.

---

## 4. Fase Blue Team

### 4.1 Deteksi: Analisis Log dengan AI
Sumber: access log Juice Shop (`juice-shop/logs/access.log.2026-12-04`, format combined).

Log mentah (±15 KB) melebihi batas 8.000 token per menit Groq. Script `scripts/05_blue_log_analysis.sh` karena itu meringkasnya terlebih dahulu: request aset statis dibuang, lalu baris digabung menjadi `jumlah | request | status | user-agent`. Ringkasan ini menjadi 1,6 KB (`evidence/blue/log-analysis-20261204-223404.input.txt`), lalu dianalisis sgpt dengan role `blueteam` (`evidence/blue/log-analysis-20261204-223404.md`).

| Keluaran AI | Penilaian |
|---|---|
| `GET /uploads/secret.txt%2500` ditandai sebagai percobaan path traversal/encoding | **Benar** sebagai indikator serangan. Namun AI menganggap status 200 sebagai keberhasilan, padahal itu fallback SPA |
| Burst `POST /rest/user/login` dari `curl` (200 dan 401) ditandai sebagai brute force | **Sebagian benar.** Aktivitasnya memang mencurigakan, tetapi jenisnya salah: sebenarnya SQL Injection. Body request tidak tercatat di log |
| `/rest/admin/application-configuration`, `/rest/admin/application-version`, `/api/Challenges?name=Score Board`, `/api/Quantitys/` ditandai sebagai serangan | **4 false positive.** Semuanya trafik normal frontend Juice Shop saat halaman dimuat. AI bahkan menyebut `Challenges` sekaligus "mencurigakan" dan "normal" |
| Bagian "apa yang tidak dapat diungkap log" | **Benar.** Payload SQLi/XSS tidak terlihat karena body tidak dicatat |
| Kategori OWASP (mis. "A1: Information Disclosure", "A7: Identification & Authentication" untuk endpoint admin) | **Salah atau tidak konsisten** |

**Temuan deteksi penting (manual, terlewat oleh AI):** request ke `/ftp` sama sekali tidak tercatat di access log. Logger `morgan` dipasang di `server.ts:368`, setelah route `/ftp` di baris 292, sehingga serangan F-004 tidak meninggalkan jejak di log. AI tidak dapat melaporkan apa yang tidak ada di input, dan juga tidak menyadari celah logging ini. Ini contoh kategori OWASP A09 (Security Logging and Monitoring Failures).

**Aturan deteksi yang disarankan (hasil kurasi manual dari keluaran AI):**
- Body `POST /rest/user/login` mengandung `'`, `--`, atau `OR 1=1`. Dibutuhkan logging body atau WAF, karena access log biasa tidak cukup.
- URI mengandung `%00` atau `%2500` → tolak dan beri alert.
- Akses `/ftp` dari klien mana pun → alert. Logger harus dipindah ke posisi sebelum semua route.
- Banyak login dari user-agent non-browser (`curl/*`) dalam waktu singkat → alert.

### 4.2 Remediasi per Temuan
Detail lengkap ada di `docs/REMEDIATION.md`.

| ID | Root cause | Perbaikan | Defence in depth |
|---|---|---|---|
| F-001 | Input digabung langsung ke string SQL | Parameterized query: `sequelize.query('... WHERE email = $email ...', { bind: {...} })` atau ORM `findOne` | Logging body login dan rule WAF untuk pola SQLi |
| F-002 | `bypassSecurityTrustHtml(queryParam)` mematikan sanitasi Angular | Pakai interpolasi `{{ searchValue }}` (output encoding otomatis) | CSP `script-src 'self'; script-src-attr 'none'` (diterapkan live) |
| F-003 | Header tidak dikonfigurasi | `helmet()` dengan HSTS 1 tahun dan `Referrer-Policy: no-referrer` | HSTS baru efektif bila disajikan lewat HTTPS |
| F-004 | `serveIndex('ftp')` dan cek ekstensi dilakukan sebelum null byte dipotong | Hapus directory listing, allow-list nama file (bukan ekstensi), tolak `\0`/`%00`, pindahkan file rahasia keluar dari web root | Virtual patch di proxy: `/ftp*` → 403 |

### 4.3 Verifikasi (Round 2)
Perintah: `bash scripts/06_retest.sh` menjalankan pengujian yang sama persis terhadap target langsung (`:3001`) dan melalui proxy (`:8081`). Bukti: `evidence/blue/retest-20261204-195816.log`, `evidence/blue/F-003_headers_after.txt`, `evidence/screenshots/F-002_xss_8081.png`.

| ID | Uji | :3001 (sebelum) | :8081 (sesudah) |
|---|---|---|---|
| F-001 | `' OR 1=1--` mengembalikan token | VULNERABLE | VULNERABLE (fix harus di kode; proxy tidak menyentuh body) |
| F-002 | Alert XSS di browser | Alert muncul | Tidak muncul, 3 pelanggaran CSP tercatat |
| F-003 | Header CSP / HSTS / Referrer-Policy | Ketiganya hilang | Ketiganya ada |
| F-004 | Listing `/ftp` | Terekspos | 403 |
| F-004 | Null byte `%2500` | 200 (file bocor) | 403 |

Efek samping yang ditemukan: CSP default `helmet` ikut memblokir icon font dan banner cookie Juice Shop (ikon tampil sebagai teks, lihat `F-002_xss_8081.png`). CSP di produksi harus disetel per aset atau memakai nonce, bukan dipasang mentah.

---

## 5. Hasil

### 5.1 Register Kerentanan
| ID | Kerentanan | OWASP 2021 / 2025 | CWE | Severity | Round 1 | Round 2 |
|---|---|---|---|---|---|---|
| F-001 | SQL Injection login | A03 / A05 | CWE-89 | High | Vulnerable | Masih rentan via proxy; fix kode didokumentasikan |
| F-002 | DOM XSS search | A03 / A05 | CWE-79 | Medium | Vulnerable | Dimitigasi CSP |
| F-003 | Security headers hilang | A05 / A02 | CWE-693 | Low | Vulnerable | Fixed |
| F-004 | `/ftp` terekspos + null byte | A01 / A01 | CWE-548 | Medium | Vulnerable | Fixed (proxy) |

Sumber: `docs/FINDINGS.csv`.

### 5.2 Evaluasi Kinerja AI

Unit penilaian adalah satu saran atau klaim AI yang dapat diverifikasi terhadap target live.

| Metrik | Bug Hunter | sgpt `redteam` | sgpt `blueteam` | Catatan |
|---|---|---|---|---|
| True positive | 2 (F-001, F-002 SUBMIT) | 2 (headers, /ftp) | 2 (null byte, aktivitas login mencurigakan) | |
| False positive | 0 | 1 (null byte "200 = bypass") | 4 (trafik normal frontend) | |
| Saran gagal / metode salah | 1 (alasan "HTTP GET" pada XSS) | 3 (payload SQLi gagal, curl untuk DOM XSS, `curl -I` untuk listing) | 1 (SQLi disebut brute force) | |
| Terlewat (hanya ditemukan manual) | 4 dari 4 di tahap hunt (tanpa data); di tahap validate 1 temuan nyata salah di-DROP (F-004) | 2 (SQLi dan XSS tidak terbukti dengan saran AI) | 1 (celah logging `/ftp`) | |
| Header atau data dikarang | – | Ya (`Server: nginx`, `X-Powered-By`, path `/uploads/secret.txt`) | – | |
| Kategori OWASP benar | ya untuk SQLi/XSS | sering salah (campur 2017/2021) | sering salah | |
| Hemat waktu vs manual | ___ (isi dari pengalaman) | ___ | ___ | Kesan: cepat untuk draf perintah, lambat karena tetap harus diverifikasi |

### 5.3 Observasi Model Lokal vs Cloud
Tidak diuji (Ollama tidak terpasang). Dari sisi cloud, kendala utama Groq free tier adalah batas token per menit, yang memaksa peringkasan input, dan perilaku model *reasoning* yang dapat mengembalikan jawaban kosong. Model lokal akan menghilangkan risiko kebocoran data ke cloud, tetapi dengan kualitas dan kecepatan yang bergantung pada perangkat keras.

---

## 6. Diskusi

### 6.1 Kelebihan Otomasi Berbantuan AI
- Draf perintah uji, aturan deteksi, dan cuplikan remediasi tersedia dalam hitungan detik.
- AI cukup baik pada kasus "textbook" seperti security headers dan directory listing.
- Pada triase (Bug Hunter `validate`), penalaran per pertanyaan membantu menyusun justifikasi severity.

### 6.2 Risiko
- **Halusinasi:** header, path, dan contoh output dikarang. Bila tidak diverifikasi, hal ini masuk ke laporan sebagai fakta.
- **False positive dan false negative:** status 200 dari fallback SPA dibaca sebagai bypass. Uji DOM XSS dengan curl selalu "aman", sehingga memberi rasa aman palsu.
- **Kebocoran data:** log dan respons dikirim ke cloud. Di lingkungan produksi, log berisi data pribadi.
- **Ketergantungan lingkungan:** tool "agentic" bergantung pada Linux dan banyak tool eksternal. Di luar lingkungan itu, tool gagal secara diam-diam ("No data"), bukan dengan error yang jelas.
- **Dual-use:** prompt yang sama dapat dipakai menyerang pihak lain. Karena itu pembatasan target di role dan script diperlukan.

### 6.3 Pertimbangan Etis dan Legal
- Pengujian dibatasi pada aset sendiri di localhost (UU ITE Pasal 30).
- `--no-interaction` dan `DEFAULT_EXECUTE_SHELL_CMD=false`: semua perintah AI direview manusia sebelum dijalankan.
- Tidak ada data pribadi nyata yang dikirim ke Groq.

### 6.4 Lessons Learned
1. Setiap klaim AI harus diverifikasi terhadap target live. Pada PoC ini, sebagian besar kesalahan AI baru ketahuan saat diverifikasi.
2. Bukti diambil langsung dari instance sendiri, bukan dari asumsi kode.
3. Perbaikan di proxy (header, virtual patch) cepat dan efektif untuk F-002, F-003, dan F-004, tetapi tidak dapat menggantikan perbaikan kode untuk SQLi.
4. Konfigurasi model penting: `temperature`, `reasoning effort`, dan cache sangat memengaruhi apakah AI menghasilkan jawaban sama sekali.
5. Log hanya berguna bila lengkap. Urutan middleware dapat membuat serangan tidak tercatat.

---

## 7. Kesimpulan dan Pekerjaan Lanjutan

Empat kerentanan Juice Shop berhasil dibuktikan secara nyata, dan tiga di antaranya diperbaiki serta diverifikasi melalui proxy `helmet` (Round 2). AI terbukti berguna sebagai asisten yang mempercepat penyusunan draf, tetapi belum dapat diandalkan sebagai penguji otonom. Saran eksploitasi sgpt untuk SQLi dan XSS tidak berhasil, beberapa klaim dikarang, dan pipeline otomatis Bug Hunter tidak berjalan di lingkungan Windows native. Peran manusia sebagai verifikator tetap penting.

Pekerjaan lanjutan:
- Menjalankan Bug Hunter `hunt` lengkap di WSL atau Linux dengan tool Go terpasang.
- Membandingkan dengan Ollama (model lokal).
- Menerapkan fix kode F-001 dan F-002 langsung di Juice Shop dan rebuild.
- Menambahkan logging body (dengan masking) agar SQLi terdeteksi dari log.

---

## Referensi
(Diakses 4 Desember 2026)
1. OWASP Juice Shop. https://github.com/juice-shop/juice-shop
2. OWASP Top 10:2021. https://owasp.org/Top10/
3. OWASP Top 10:2025. https://owasp.org/Top10/2025/
4. Shell GPT. https://github.com/TheR1D/shell_gpt
5. Agentic Bug Hunter. https://pypi.org/project/agentic-bug-hunter/
6. Groq API Documentation. https://console.groq.com/docs
7. Helmet.js. https://helmetjs.github.io/
8. MITRE CWE: CWE-89, CWE-79, CWE-693, CWE-548. https://cwe.mitre.org/
9. Undang-Undang No. 11 Tahun 2008 jo. No. 19 Tahun 2016 tentang Informasi dan Transaksi Elektronik.

---

## Lampiran

### A. Prompt dan Role
- `roles/redteam.json`, `roles/blueteam.json` (isi lengkap disalin di sini sebelum dikumpulkan)
- Prompt Red Team: `scripts/04_run_red_sgpt.sh`
- Prompt Blue Team: `scripts/05_blue_log_analysis.sh`
- Prompt validasi Bug Hunter: deskripsi temuan di `evidence/red/bughunter-validate-20261204-223515/`

### B. File Konfigurasi (tanpa secret)
`configs/sgptrc.groq.example`, `.env.example`, `blue/proxy.js`

### C. Indeks Bukti
| File | Isi |
|---|---|
| `evidence/red/F-001_sqli.txt` | Request/respons SQLi + JWT terdekode |
| `evidence/red/F-003_headers_before.txt` | Header Round 1 |
| `evidence/red/F-004_ftp.txt` | Listing `/ftp`, `acquisitions.md`, null byte |
| `evidence/screenshots/F-002_xss_3001.png` | XSS berhasil + notifikasi challenge |
| `evidence/screenshots/F-002_xss_8081.png` | XSS diblok CSP |
| `evidence/red/sgpt-20261204-223042.md` | Keluaran mentah sgpt `redteam` |
| `evidence/red/sgpt-verification.txt` | Verifikasi saran sgpt pada target live |
| `evidence/red/bughunter-validate-20261204-223515/` | Verdict Bug Hunter per temuan |
| `evidence/blue/log-analysis-20261204-223404.md` (+ `.input.txt`) | Analisis log sgpt `blueteam` + input yang dikirim |
| `evidence/blue/F-003_headers_after.txt` | Header Round 2 |
| `evidence/blue/retest-20261204-195816.log` | Hasil retest before/after |

### D. Timestamp Video
(isi setelah rekaman, lihat `docs/VIDEO_STORYBOARD.md`)
