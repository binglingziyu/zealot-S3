// Run after direct.cjs in the disposable browser environment.
const { localBrowser } = require('./local.cjs');
const assert = require('node:assert/strict');
const fixture = require(process.env.BROWSER_FIXTURE || '/tmp/zealot-browser-fixture.json');
const origin = 'http://127.0.0.1:18902';

(async () => {
  const { browser, page } = await localBrowser();
  try {
    await page.goto(origin + '/users/sign_in');
    await page.locator('#user_email').first().fill('s3-test@zealot.test');
    await page.locator('#user_password').fill('s3-test-admin-password');
    await Promise.all([
      page.waitForURL(url => !url.pathname.includes('sign_in')),
      page.locator('input[type=submit]').first().click()
    ]);

    const channel = '/' + fixture.ios_path.split('/')[2];
    for (const path of ['/', '/apps', '/users/appearance', fixture.ios_path, channel + '/versions', channel + '/overview', channel, '/admin/settings', '/apps/' + fixture.app_id]) {
      const response = await page.goto(origin + path);
      assert(response.ok() && new URL(page.url()).pathname === path, path);
      if (path === channel) await page.locator('.app-detail').first().waitFor();
      await page.evaluate(() => document.fonts.ready);
      for (const width of [320, 375, 390, 430, 640, 768, 1280]) {
        await page.setViewportSize({width, height: 850});
        // Wait for the drawer transition and the debounced breadcrumbs.
        await page.waitForTimeout(500);
        if (width < 768) {
          const clipped = await page.evaluate(() => {
            const selectors = [
              '.d-stat-title', '.d-stat-value', '#apps a.truncate', '.toolbar > .d-join',
              '#change_appearance li', 'form[data-controller~="bulk-operation"] .card-body',
              '.breadcrumbs > li:last-child > a', '.card-tools .d-btn:not(.d-tooltip)'
            ];
            return Array.from(document.querySelectorAll(selectors.join(',')))
              .filter(el => el.clientWidth && (el.scrollWidth > el.clientWidth + 2 || el.scrollHeight > el.clientHeight + 2))
              .map(el => el.className);
          });
          assert.deepEqual(clipped, [], path + ' clipped content at ' + width + ': ' + clipped);
        }
        const actual = await page.evaluate(() => document.documentElement.scrollWidth);
        assert(actual <= width, path + ' viewport ' + width + ' document ' + actual);
      }
    }
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exit(1); });
