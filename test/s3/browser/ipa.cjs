const { localBrowser } = require('./local.cjs');
const fs = require('fs');
(async () => {
 const fixture = JSON.parse(fs.readFileSync('/tmp/zealot-browser-fixture.json'));
 const { browser, page } = await localBrowser();
 const assert = require('node:assert/strict');
 const dir = process.env.IPA_TEST_DIR;
 assert(dir);
 try {
 await page.goto('http://127.0.0.1:18902/users/sign_in');
 await page.locator('#user_email').first().fill('s3-test@zealot.test');
 await page.locator('#user_password').fill('s3-test-admin-password');
 await Promise.all([page.waitForURL(u=>!u.pathname.includes('sign_in')),page.locator('input[type=submit]').first().click()]);

 await page.setViewportSize({width:375,height:860});
 for (const [file, error] of [['metadata.ipa', 'macOS'], ['broken.ipa', '签名验证失败'], ['canonical.ipa', null]]) {
   await page.goto('http://127.0.0.1:18902' + fixture.ios_path);
   await page.locator('#direct-file').setInputFiles(dir + '/' + file);
   const stepList = page.locator('[data-direct-upload-target=steps]');
   const status = page.locator('[data-direct-upload-target=status]');
   await page.locator('[data-direct-upload-target=submit]').click();
   await stepList.waitFor();
   assert((await status.innerText()).includes('可以关闭窗口'));
   assert((await stepList.innerText()).includes('校验签名'));
   assert(await stepList.evaluate(el => el.scrollWidth <= el.clientWidth + 1));
   if (error) {
     await status.filter({hasText: error}).waitFor({timeout:120000});
     assert(await page.locator('[data-direct-upload-target=retry]').isHidden());
     console.log(file, await status.innerText());
   } else {
     await status.filter({hasText: '已完成'}).waitFor({timeout:120000});
     await page.waitForURL(u=>/\/releases\/\d+$/.test(u.pathname));
     console.log('verified IPA published');
   }
 }
 } finally { await browser.close(); }
})().catch(e=>{console.error(e.message);process.exit(1)});
