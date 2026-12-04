// Round 2 (Blue Team): reverse proxy di depan Juice Shop.
// F-003: tambah security headers via helmet. F-004: tolak /ftp (virtual patch).
// Jalankan: node blue/proxy.js   -> proxy di :8081, upstream Juice Shop di :3001
const http = require('http');
const helmet = require('helmet').default ?? require('helmet');

const UPSTREAM = { host: '127.0.0.1', port: +(process.env.UPSTREAM_PORT || 3001) };
const PORT = +(process.env.PORT || 8081);

const secure = helmet({
  hsts: { maxAge: 31536000, includeSubDomains: true }, // dikirim walau HTTP; efektif saat di belakang TLS
  referrerPolicy: { policy: 'no-referrer' },
});

http.createServer((req, res) => {
  secure(req, res, () => {
    // F-004: directory /ftp (termasuk varian encoding & null byte) tidak boleh diakses publik
    let path = req.url;
    try { path = decodeURIComponent(path); } catch { return res.writeHead(400).end('Bad Request'); }
    if (/^\/+ftp(\/|$|\?)/i.test(path.replace(/\0/g, ''))) {
      res.writeHead(403, { 'Content-Type': 'text/plain' });
      return res.end('Forbidden');
    }
    const up = http.request({ ...UPSTREAM, path: req.url, method: req.method, headers: req.headers }, (u) => {
      // ponytail: header upstream ditimpa oleh helmet hanya jika helmet sudah set; header lain dilewatkan apa adanya
      for (const [k, v] of Object.entries(u.headers)) if (!res.hasHeader(k)) res.setHeader(k, v);
      res.writeHead(u.statusCode);
      u.pipe(res);
    });
    up.on('error', () => { res.writeHead(502); res.end('Upstream down'); });
    req.pipe(up);
  });
}).listen(PORT, '127.0.0.1', () => console.log(`proxy http://127.0.0.1:${PORT} -> ${UPSTREAM.host}:${UPSTREAM.port}`));
