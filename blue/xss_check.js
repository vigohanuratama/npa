// F-002: buka payload XSS di halaman search, catat apakah alert() muncul, simpan screenshot.
// Pakai Edge yang sudah terpasang (tanpa download browser). Usage: node blue/xss_check.js [baseUrl ...]
const { chromium } = require('playwright-core');
const path = require('path');

const PAYLOAD = '<iframe src="javascript:alert(`xss`)">';
const targets = process.argv.slice(2).length ? process.argv.slice(2) : ['http://127.0.0.1:3001', 'http://127.0.0.1:8081'];
const OUT = path.join(__dirname, '..', 'evidence', 'screenshots');

(async () => {
  const browser = await chromium.launch({ channel: 'msedge', headless: true });
  for (const base of targets) {
    const page = await browser.newPage();
    let alerted = null;
    const csp = [];
    page.on('dialog', (d) => { alerted = d.message(); d.dismiss(); });
    page.on('console', (m) => /Content Security Policy/i.test(m.text()) && csp.push(m.text()));
    await page.goto(`${base}/#/search?q=${encodeURIComponent(PAYLOAD)}`);
    await page.waitForTimeout(5000);
    const shot = path.join(OUT, `F-002_xss_${new URL(base).port}.png`);
    await page.screenshot({ path: shot });
    console.log(`${base} | alert: ${alerted ?? 'TIDAK muncul'} | CSP violations: ${csp.length} | ${path.relative(process.cwd(), shot)}`);
    if (csp[0]) console.log('  CSP:', csp[0].slice(0, 200));
    await page.close();
  }
  await browser.close();
})();
