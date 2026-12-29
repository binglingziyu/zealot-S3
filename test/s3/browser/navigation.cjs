const { localBrowser } = require('./local.cjs');
const assert = require('node:assert/strict');
const fixture = JSON.parse(require('fs').readFileSync('/tmp/zealot-browser-fixture.json'));
const origin = 'http://127.0.0.1:18902';

(async () => {
 const { browser, page } = await localBrowser();
 try {
 await page.goto('http://127.0.0.1:18902/users/sign_in');
 await page.locator('#user_email').first().fill('s3-test@zealot.test');
 await page.locator('#user_password').fill('s3-test-admin-password');
 await Promise.all([page.waitForURL(u=>!u.pathname.includes('sign_in')),page.locator('input[type=submit]').first().click()]);

 for (const width of [375, 1365]) {
   await page.setViewportSize({width, height: 900});
   for (const path of ['/', '/apps', '/apps/' + fixture.app_id, '/groups', '/storage_profiles']) {
     const response = await page.goto(origin + path);
     assert.equal(response.status(), 200, path);
     await page.locator('main#main-content').waitFor();
     assert.equal(await page.locator('a[href*="organizations/new"], a[href*="donate"], a[href*="pricing"]').count(), 0);
     if (width === 375) {
       await page.locator('label[for="zealot-drawer"][aria-label="open sidebar"]').first().click();
       await page.locator('#zealot-drawer:checked').waitFor({state: 'attached'});
       await page.locator('#zealot-drawer').evaluate(el => el.click());
     }
     console.log(width, path, 'OK');
   }
   const table = page.locator('.storage-list');
   assert.equal(await table.evaluate(el => getComputedStyle(el).display), width === 375 ? 'block' : 'table');
   assert(await table.evaluate(el => el.getBoundingClientRect().right <= innerWidth + 1));
   assert(await page.locator('.storage-actions').evaluateAll(els => els.length && els.every(el => el.scrollWidth <= el.clientWidth + 1)));
   await page.locator('.theme-switch > button').click();
   const mode = width === 375 ? 'dark' : 'light';
   const choice = page.locator('[data-appearance="' + mode + '"]');
   await choice.click();
   await page.reload();
   await page.locator('[data-appearance="' + mode + '"][aria-checked=true]').waitFor({state: 'attached'});
   await page.keyboard.press('Tab');
   assert(await page.locator('.skip-link').evaluate(el => el === document.activeElement));
   await page.keyboard.press('Enter');
   await page.waitForFunction(() => document.activeElement.id === 'main-content');
   console.log(width, 'storage layout, theme persistence and skip link OK');
 }
 } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exit(1); });
