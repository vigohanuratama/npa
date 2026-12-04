# Storyboard Video PoC — Ceritanya, dan Kenapa Tiap Efek Bisa Terjadi

> File ini adalah **"kenapa"**-nya. Perintah persis dan urutan klik ada di `docs/VIDEO_SCRIPT.md` (**"apa"**-nya).
> Baca ini sebelum rekam, supaya waktu ngomong di video kita *paham* yang terjadi, bukan cuma baca naskah.
> **A** = Red Team, **B** = Blue Team. Target durasi ±12 menit.

---

## Premis cerita

Bayangin kita dev di sebuah startup e-commerce kecil. Aplikasinya sudah jalan, user sudah ada, tapi belum pernah di-pentest.
Budget buat pentester profesional nggak ada. Pertanyaannya: **"Kalau kita pakai AI gratisan buat nyerang dan bertahan, seberapa jauh kita bisa?"**

Aplikasi "startup" kita adalah **OWASP Juice Shop**, toko online yang memang sengaja dibuat bolong buat latihan.
Kita jalankan dua versi dari aplikasi yang sama:

- **`:3001`**: aplikasinya apa adanya, belum di-hardening. Ini **"before"**.
- **`:8081`**: aplikasi yang sama di belakang reverse proxy buatan Blue Team. Ini **"after"**.

Alur ceritanya: **serang → ketahuan → benerin → serang lagi → nilai AI-nya jujur-jujuran.**

---

## Babak 1 — Panggung (0:00–2:45)

### Scene 1 · Pembukaan · A + B

**Yang terjadi:** Kenalan, sebut tujuan, dan tegaskan batasan: yang diserang cuma laptop sendiri.

**Kenapa harus disebut di awal:** Di dunia kerja, pentest tanpa izin tertulis itu kriminal, bukan "ngetes". Di Indonesia ada UU ITE Pasal 30.
Makanya *scope* adalah hal pertama yang disepakati sebelum satu paket pun dikirim. Kita tunjukin bahwa kita paham itu.

### Scene 2 · Lab · B

**Yang terjadi:** Tunjukin T1 (Juice Shop di 3001) dan T2 (proxy di 8081).

**Kenapa pakai proxy, bukan langsung edit kode Juice Shop:** Di kantor, ini namanya *virtual patching*.
Kalau ada bug di production dan tim dev butuh seminggu buat fix, tim security bisa pasang "tameng" di depan aplikasi (reverse proxy / WAF) hari itu juga.
Kelebihannya cepat dan nggak nyentuh kode. Kekurangannya cuma bisa nahan serangan yang kelihatan dari luar. Ini nanti jadi *plot twist* di Babak 6.

### Scene 3 · Backend AI · A

**Yang terjadi:** Tunjukin `roles/redteam.json`, lalu `sgpt "say OK"`.

**Kenapa role-nya dibatasi:** Role itu *system prompt*, semacam job description untuk AI-nya.
Kita kunci targetnya cuma `127.0.0.1:3001/8081`, dan formatnya wajib "kategori OWASP + 1 perintah + hasil positif kayak apa".
Tanpa batasan, LLM cenderung ngasih jawaban panjang dan generik.

**Kenapa `--no-interaction`:** AI cuma boleh *nyaranin*. Manusia yang review dan eksekusi.
Kalau AI salah nulis perintah (dan nanti kita lihat dia memang salah), nggak ada yang rusak.

---

## Babak 2 — Si penyerang percaya AI, dan AI-nya kepleset (2:45–5:15)

### Scene 4a–4b · AI nyaranin SQLi, ternyata gagal · A

**Yang terjadi:** sgpt nyaranin email `admin@example.com' OR '1'='1`. Dijalankan, hasilnya **"Invalid email or password"**.

**Kenapa gagal:** Query login Juice Shop (`routes/login.ts` baris 34) kira-kira begini:

```sql
SELECT * FROM Users WHERE email = '<input>' AND password = '<hash>' AND deletedAt IS NULL
```

Payload AI menghasilkan:

```sql
WHERE email = 'admin@example.com' OR '1'='1' AND password = '<hash>' AND deletedAt IS NULL
```

Di SQL, **`AND` dievaluasi duluan sebelum `OR`**, persis kayak `*` sebelum `+` di matematika. Jadi database membacanya:

```sql
email = 'admin@example.com'  OR  ('1'='1' AND password = '<hash>' AND ...)
```

Bagian kiri salah (email admin Juice Shop itu `admin@juice-sh.op`, bukan `admin@example.com`).
Bagian kanan masih ngecek password, dan password kita ngasal. Hasilnya nol baris, jadi login gagal.

**Pelajarannya:** AI ngasih payload "textbook" yang kelihatan meyakinkan, tapi nggak memperhitungkan struktur query sebenarnya. Catatan pertama di rapor AI.

### Scene 4c · Payload yang benar · A

**Yang terjadi:** Pakai `' OR 1=1--`. Server balas **token JWT**. Kita login sebagai **admin**.

**Kenapa berhasil:**

```sql
WHERE email = '' OR 1=1-- ' AND password = ... (diabaikan)
```

`--` adalah komentar di SQL, jadi **seluruh pengecekan password dibuang**. `OR 1=1` bikin semua baris cocok.
Kodenya ambil baris pertama (`plain: true`), dan user pertama di database adalah admin (id 1).

**Akar masalahnya:** input user ditempel langsung ke string SQL pakai template literal `${req.body.email}`.
Ini jenis kode yang di code review kantor langsung di-*request changes*. Fix-nya parameterized query.

> F-001 · SQL Injection · OWASP A05:2025 · CWE-89 · **High**, karena bisa jadi admin tanpa password.

---

## Babak 3 — Tiga pintu lain yang kebuka (5:15–6:45)

### Scene 5a · DOM XSS · A

**Yang terjadi:** Buka `/#/search?q=<iframe src="javascript:alert(`xss`)">`. Alert muncul.

**Kenapa bisa:** Halaman hasil search (Angular) nampilin kata kunci pakai `bypassSecurityTrustHtml`.
Sebenarnya Angular punya sanitizer bawaan yang otomatis buang HTML berbahaya, dan fungsi ini secara harfiah artinya "matikan sanitizer, saya percaya input ini".
Hasilnya, `<iframe>` dari URL dirender jadi HTML asli dan `javascript:` di dalamnya dieksekusi.

**Kenapa saran AI (pakai curl) pasti gagal:** Semua yang ada setelah tanda `#` di URL **nggak pernah dikirim ke server**. Itu murni urusan browser.
Server cuma lihat `GET /`, dan payload-nya diproses JavaScript di sisi client. curl nggak menjalankan JavaScript, jadi nggak akan pernah lihat alert-nya.
Ini bedanya **DOM XSS** dengan reflected XSS, dan AI-nya nggak menangkap perbedaan itu.

> F-002 · XSS · A05:2025 · CWE-79 · **Medium**

### Scene 5b · Security headers · A

**Yang terjadi:** `curl -sI` nggak menampilkan `Content-Security-Policy`, `Strict-Transport-Security`, maupun `Referrer-Policy`.

**Kenapa ini masalah:** Header ini instruksi dari server ke browser:

- **CSP**: "Script cuma boleh dari domain saya sendiri." Kalau ada, XSS di atas bakal diblok browser walaupun bug-nya masih ada.
- **HSTS**: "Selalu pakai HTTPS ke saya." Mencegah downgrade ke HTTP.
- **Referrer-Policy**: "Jangan bocorin URL halaman saya ke situs lain."

Nggak ada header-nya bukan berarti langsung bisa diserang, tapi lapisan pertahanannya hilang. Makanya severity-nya **Low**.
Untuk yang ini saran AI **tepat**.

> F-003 · A02:2025 Security Misconfiguration · CWE-693 · **Low**

### Scene 5c · /ftp terekspos + null byte · A

**Yang terjadi:** `/ftp` menampilkan daftar file. `acquisitions.md` (dokumen *confidential*) bisa dibaca tanpa login.
`package.json.bak` diblok **403**, tapi `package.json.bak%2500.md` **lolos**.

**Kenapa directory listing:** `server.ts` baris 292 memasang `serveIndex('ftp')`, middleware yang memang tugasnya bikin daftar isi folder.
Kayak folder Google Drive yang di-set "anyone with the link" tanpa sadar.

**Kenapa null byte lolos (ini yang menarik):**

1. Kita kirim `%2500`. Express men-decode URL sekali, jadi `%25` berubah jadi `%` dan hasilnya string `package.json.bak%00.md`.
2. Pengecekan pertama `endsWith('.md')` → ✅ lolos, karena string-nya memang berakhir `.md`.
3. Setelah lolos, kode memanggil `cutOffPoisonNullByte()` yang **memotong semua setelah `%00`**, jadi tinggal `package.json.bak`.
4. File `.bak` pun dikirim.

Masalahnya **urutan**: validasi dulu, baru dibersihkan. Harusnya dibalik: normalisasi dulu, baru divalidasi.
Bug kayak gini sering muncul di kerjaan nyata waktu validasi dan sanitasi ditulis orang yang beda di waktu yang beda.

> F-004 · A01:2025 Broken Access Control · CWE-548 · **Medium**

---

## Babak 4 — Hakim AI yang plin-plan (6:45–7:45)

### Scene 6 · Bug Hunter validate · A

**Yang terjadi:** Temuan /ftp diberikan ke Agentic Bug Hunter. Dia menjawab **YES** di hampir semua pertanyaan triase ("bisa dieksploitasi", "triager akan anggap ini bug nyata"),
tapi verdict akhirnya **DROP**. Temuan nyata dibuang. Itu **false negative**.

**Kenapa bisa kontradiktif:** LLM nggak "berpikir" secara konsisten dari awal sampai akhir. Tiap jawaban adalah prediksi token berikutnya.
Jawaban Q1–Q7 dan verdict akhir bisa ditarik ke arah berbeda, misalnya oleh aturan internal tool yang dirancang untuk *bug bounty*,
di mana temuan "information disclosure" sering dianggap low-value.
Ditambah lagi, kita pakai `--temperature 1` (wajib, biar gpt-oss nggak balas kosong), yang bikin jawabannya lebih acak.

**Kenapa nggak pakai `bughunter hunt`:** Mode hunt butuh Linux plus tool Go (nuclei, httpx). Di Windows native nggak jalan, dan disk kita nggak cukup buat WSL.
Jadi yang kita demo-kan adalah bagian AI-nya, yaitu triase.

> Kalau pas rekam hasilnya beda (misal SUBMIT), justru bagus. Tunjukin, lalu buka hasil run sebelumnya: "Input sama, jawaban beda. AI-nya nggak konsisten."

---

## Babak 5 — Si penjaga baca CCTV (7:45–9:00)

### Scene 7 · Analisis log pakai AI · B

**Yang terjadi:** B kasih access log Juice Shop ke sgpt role `blueteam`.

**Kenapa log-nya diringkas dulu:** Groq free tier dibatasi ±8.000 token per menit, sementara log mentah jauh lebih besar.
Script `05_blue_log_analysis.sh` membuang file statis (`.js`, `.css`, gambar) lalu mengelompokkan request yang sama. Ini trade-off nyata pakai AI gratisan.

**Hasilnya campur aduk:**

- ✅ AI benar menandai request null byte dan rentetan login dari `curl`.
- ❌ AI menyebut login itu **brute force**, padahal SQL injection.
  **Kenapa:** access log (format `combined`) cuma mencatat method, URL, status, dan user-agent. **Body request nggak dicatat.**
  Payload `' OR 1=1--` ada di body JSON, jadi dari sudut pandang AI yang kelihatan cuma "banyak POST /login dari curl", dan kesimpulannya brute force.
  Tebakan yang masuk akal dari data yang kurang.
- ❌ 4 request normal (misal `/rest/admin/application-configuration`) dianggap serangan. Padahal itu dipanggil frontend Juice Shop sendiri setiap kali halaman dibuka.
  AI lihat kata "admin" di URL lalu curiga. Itu **false positive**.

### Plot twist: CCTV-nya dipasang di lorong yang salah

Semua serangan ke `/ftp` **nggak tercatat sama sekali** di log.

**Kenapa:** Di Express, middleware dieksekusi **berurutan sesuai urutan `app.use()`**.
Route `/ftp` dipasang di `server.ts` baris 292, sedangkan logger (`morgan`) baru dipasang di baris 368.
Request ke `/ftp` sudah dijawab dan selesai sebelum sampai ke logger.

Ibaratnya CCTV dipasang di lorong belakang, padahal maling masuk lewat pintu depan.
**AI nggak bisa menganalisis apa yang nggak pernah tercatat.** Ini temuan tambahan: **OWASP A09, Logging & Monitoring Failures**.

---

## Babak 6 — Pasang kunci (9:00–10:00)

### Scene 8 · Remediasi · B

| Temuan | Fix di kode (permanen) | Fix di proxy (cepat) |
|---|---|---|
| F-001 SQLi | Parameterized query: input dikirim sebagai *data*, bukan bagian dari SQL | ❌ Nggak bisa, karena query-nya di dalam aplikasi |
| F-002 XSS | Hapus `bypassSecurityTrustHtml`, biarkan sanitizer Angular kerja | ✅ CSP dari helmet |
| F-003 Headers | Pasang `helmet` di `server.ts` | ✅ helmet di proxy |
| F-004 /ftp | Matikan `serveIndex`, allow-list nama file, normalisasi dulu baru validasi | ✅ Proxy tolak semua `/ftp*` |

**Kenapa parameterized query beres:** Database menerima *template* query dan *nilai* secara terpisah.
Apa pun isi email-nya, termasuk `' OR 1=1--`, cuma dianggap teks biasa yang dicari di kolom email, bukan perintah SQL.

**Kenapa proxy juga decode URL sebelum ngecek `/ftp`:** Supaya varian `%2566tp` atau null byte nggak bisa nyelip.
Ini pelajaran dari F-004 tadi: **normalisasi dulu, baru validasi.**

---

## Babak 7 — Round 2: serangan yang sama, hasil beda (10:00–11:00)

### Scene 9 · Retest · A + B

**Yang terjadi:**

1. Payload XSS yang sama lewat `:8081` → **nggak ada alert**.
2. `/ftp` lewat `:8081` → **Forbidden**.
3. `06_retest.sh` → di 3001 semua VULNERABLE, di 8081 F-002/F-003/F-004 FIXED, **F-001 masih VULNERABLE**.

**Kenapa XSS nggak jalan padahal bug-nya masih ada:** Kode Angular-nya masih pakai `bypassSecurityTrustHtml`, dan `<iframe>` tetap dirender.
Tapi helmet mengirim CSP `script-src 'self'`, yang artinya browser cuma boleh menjalankan script dari file milik domain sendiri.
URL `javascript:` dihitung sebagai *inline script*, jadi browser menolak menjalankannya. Pesannya kelihatan di F12 → Console.
Bug-nya masih ada, tapi **dampaknya dinetralkan**. Itulah *defense in depth*.

**Kenapa F-001 masih VULNERABLE dan itu justru benar:** Proxy cuma lihat HTTP yang lewat.
Payload SQLi ada di body JSON yang bentuknya sah, dan kerusakannya terjadi *di dalam* aplikasi waktu string SQL dirakit.
Proxy bisa saja dikasih aturan "blok kalau ada `' OR`", tapi itu gampang di-bypass (encoding, spasi, komentar) dan rawan memblok user asli.
**Fix yang benar cuma di kode.** Kita sengaja nggak memalsukan hasil ini, karena laporan yang jujur lebih berharga daripada tabel yang semuanya hijau.

**Efek samping (opsional disebut):** CSP default helmet ikut memblok beberapa ikon dan banner cookie Juice Shop.
Di production, CSP selalu perlu di-*tune*. Nggak bisa asal pasang default.

---

## Epilog — Rapor AI (11:00–12:15)

### Scene 10 · Evaluasi · A + B

| Tool | Benar | Salah |
|---|---|---|
| sgpt `redteam` | Header (F-003), arah pengujian /ftp | Payload SQLi gagal, metode XSS salah (curl), contoh null byte dikarang |
| sgpt `blueteam` | Deteksi null byte + burst login | SQLi dibaca brute force, 4 false positive, nggak sadar log /ftp kosong |
| Bug Hunter validate | SQLi & XSS divalidasi | Temuan /ftp nyata di-DROP, jawaban beda antar run |

**Kenapa AI-nya sering meleset:**

- **Konteks kurang.** AI nggak lihat source code, body request, atau isi database. Dia nebak dari pola umum.
- **Model kecil + gratis.** gpt-oss-20b dengan batas token, jadi input harus dipotong.
- **Halusinasi.** LLM dilatih untuk menghasilkan jawaban yang *terdengar* benar, bukan yang *diverifikasi* benar.

### Scene 11 · Kesimpulan · A + B

> "AI itu kayak junior engineer yang cepat banget nulis draf, tapi semua kerjaannya tetap harus di-review senior.
> Dia mempercepat pembuatan perintah, analisis, dan perbaikan, tapi belum bisa dipercaya sebagai pentester otonom.
> Setiap output AI harus diverifikasi ke target nyata."

---

## Checklist sebelum rekam

- [ ] A dan B sudah baca file ini, bisa jelasin "kenapa" tiap scene **pakai bahasa sendiri** (bukan baca teks).
- [ ] Lab jalan sesuai `docs/SETUP.md` §6 (retest hasilnya sesuai).
- [ ] `.env` / `.sgptrc` nggak kebuka di layar mana pun.
- [ ] Kedua anggota kebagian bicara.
