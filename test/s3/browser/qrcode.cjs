const { localBrowser } = require('./local.cjs');
const assert = require('node:assert/strict');
const { QR_RELEASE, QR_CODE, QR_CHANNEL, QR_OUTPUT } = process.env;
assert(QR_RELEASE && QR_CODE && QR_CHANNEL && QR_OUTPUT);
const origin = 'http://127.0.0.1:18902';

(async () => {
 const { browser, page } = await localBrowser();
 try {
 await page.goto('http://127.0.0.1:18902/users/sign_in');
 await page.locator('#user_email').first().fill('s3-test@zealot.test');
 await page.locator('#user_password').fill('s3-test-admin-password');
 await Promise.all([page.waitForURL(u=>!u.pathname.includes('sign_in')),page.locator('input[type=submit]').first().click()]);

 const images = [];
 page.on('request', r => { if (new URL(r.url()).pathname.includes('/qrcode')) images.push(r.url()); });
 const pages = { release: QR_RELEASE, udid: '/udid', install: '/' + QR_CODE,
   platform: '/install_links/' + QR_CODE + '/channels/' + QR_CHANNEL };
 page.setDefaultTimeout(6000);
 for (const [name, path] of Object.entries(pages)) {
   const res = await page.goto(origin + path);
   assert.equal(res.status(), 200, path);
   const qr = page.locator('.themed-qrcode svg');
   await qr.waitFor();
   const value = await page.locator('.themed-qrcode').getAttribute('data-qrcode-url-value');
   const expectedPath = name === 'release' ? QR_RELEASE.replace('/channels/', '/').replace('/releases/', '/') :
     name === 'udid' ? '/udid' : '/' + QR_CODE;
   assert.equal(new URL(value).pathname, expectedPath);
   console.log(name, value);
   for (const mode of ['light', 'dark', 'auto']) {
     await page.emulateMedia({ colorScheme: mode === 'light' ? 'dark' : 'light' });
     await page.locator('.theme-switch > button').click();
     await page.locator('[data-appearance="' + mode + '"]').click();
     for (const expected of mode === 'auto' ? ['light', 'dark'] : [mode]) {
       if (mode === 'auto') await page.emulateMedia({ colorScheme: expected });
       await page.locator('body[data-resolved-appearance="' + expected + '"]').waitFor();
       const color = await qr.evaluate(el => getComputedStyle(el).backgroundColor);
       assert.equal(color, expected === 'dark' ? 'rgb(11, 18, 32)' : 'rgb(255, 255, 255)');
       await qr.screenshot({path: QR_OUTPUT + '/qr-' + name + '-' + mode + '-' + expected + '.png'});
     }
   }
 }
 assert.deepEqual(images, []);
 } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
