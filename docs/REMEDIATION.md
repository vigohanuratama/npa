# Remediasi per Temuan (Blue Team)

Target: OWASP Juice Shop v20.5.0 (native Node.js v24.18.0, `http://127.0.0.1:3001`).
Fix live: reverse proxy `blue/proxy.js` (helmet) di `http://127.0.0.1:8081`.
Bukti before/after: `evidence/blue/retest-*.log` (jalankan `bash scripts/06_retest.sh`).

| ID | Jenis fix | Didemonstrasikan | Round 2 |
|----|-----------|------------------|---------|
| F-001 | Kode: parameterized query | Cuplikan kode | Masih rentan via proxy (fix harus di kode) |
| F-002 | Kode: hapus `bypassSecurityTrustHtml` + CSP (defence in depth) | Live (CSP via proxy) + cuplikan kode | Alert tidak muncul, 3 pelanggaran CSP tercatat |
| F-003 | Konfigurasi: security headers (helmet) | Live (proxy) | CSP, HSTS, Referrer-Policy muncul |
| F-004 | Matikan listing + allow-list + tolak null byte | Live (virtual patch di proxy) + cuplikan kode | `/ftp` → 403, `%2500` → 403 |

---

## F-001 SQL Injection (login bypass) — CWE-89

**Root cause** — `routes/login.ts:34`: input user disambung langsung ke string SQL.

```ts
// BEFORE (rentan)
models.sequelize.query(
  `SELECT * FROM Users WHERE email = '${req.body.email || ''}' AND password = '${security.hash(req.body.password || '')}' AND deletedAt IS NULL`,
  { model: UserModel, plain: true })
```

Payload `' OR 1=1--` mengubah query menjadi `... WHERE email = '' OR 1=1--' AND password = ...` (sisanya jadi komentar), sehingga user pertama (admin) yang dikembalikan.

```ts
// AFTER (parameterized query / bind parameters)
models.sequelize.query(
  'SELECT * FROM Users WHERE email = $email AND password = $password AND deletedAt IS NULL',
  { bind: { email: req.body.email || '', password: security.hash(req.body.password || '') },
    model: UserModel, plain: true })
// Lebih baik lagi: pakai ORM, mis. UserModel.findOne({ where: { email, password } })
```

**Deteksi** — pola di log/WAF: `'`, `--`, `OR 1=1` pada body `POST /rest/user/login`.
**Verifikasi** — ulangi payload; respons harus `401 Invalid email or password.`

## F-002 DOM XSS (search) — CWE-79

**Root cause** — `frontend/src/app/search-result/search-result.component.ts:146`: query dari URL ditandai "aman" lalu dirender sebagai HTML.

```ts
// BEFORE
this.searchValue = this.sanitizer.bypassSecurityTrustHtml(queryParam)
// template: <span [innerHTML]="searchValue">
```

```ts
// AFTER — biarkan Angular meng-encode output
this.searchValue = queryParam
// template: <span>{{ searchValue }}</span>
```

**Defence in depth (live)** — header `Content-Security-Policy: script-src 'self'; script-src-attr 'none'` dari proxy memblok eksekusi `javascript:` di iframe walau sink-nya masih ada (bukti: `evidence/screenshots/F-002_xss_8081.png`).
**Efek samping yang tercatat** — CSP default helmet ikut memblok icon font dan cookie banner Juice Shop (ikon tampil sebagai teks). Di produksi, policy perlu disetel per-aset (atau pakai nonce), bukan dipasang mentah.

## F-003 Security headers hilang — CWE-693

**Root cause** — Juice Shop sengaja tidak memasang CSP/HSTS/Referrer-Policy (capture langsung: `evidence/red/F-003_headers_before.txt`).

```js
// AFTER — blue/proxy.js
const secure = helmet({
  hsts: { maxAge: 31536000, includeSubDomains: true },
  referrerPolicy: { policy: 'no-referrer' },
})
```

Hasil: `evidence/blue/F-003_headers_after.txt`. Catatan: HSTS hanya berlaku di HTTPS; di lab HTTP header terkirim tapi diabaikan browser.

## F-004 Direktori `/ftp` terekspos — CWE-548

**Root cause** — `server.ts:292-293` memasang `serveIndex('ftp')` (directory listing) dan `routes/fileServer.ts` mengecek ekstensi **sebelum** memotong null byte, sehingga `package.json.bak%2500.md` lolos cek `.md` lalu disajikan sebagai `package.json.bak`.

```ts
// BEFORE (server.ts)
app.use('/ftp', serveIndexMiddleware, serveIndex('ftp', { icons: true }))
// BEFORE (fileServer.ts)
if (file && (endsWithAllowlistedFileType(file) || ...)) {
  file = security.cutOffPoisonNullByte(file)   // dipotong SETELAH cek
```

```ts
// AFTER
// server.ts: hapus serveIndex untuk /ftp (tanpa directory listing)
const PUBLIC_FILES = new Set(['legal.md'])          // allow-list nama file, bukan ekstensi
function verify (file: string, res: Response, next: NextFunction) {
  if (file.includes('\0') || file.includes('%00') || !PUBLIC_FILES.has(file)) {
    return res.status(403).end()
  }
  res.sendFile(path.resolve('ftp/', file))
}
// File rahasia (acquisitions.md, *.bak, *.kdbx) dipindah keluar dari web root.
```

**Live (virtual patch)** — proxy menolak semua path `/ftp` (setelah decode & buang null byte) dengan 403.
**Verifikasi** — `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8081/ftp` → `403`.
