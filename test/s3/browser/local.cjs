const { chromium } = require('playwright');

exports.localBrowser = async () => {
 const browser = await chromium.launch({headless: true, args: ['--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1']});
 const context = await browser.newContext({viewport:{width:1365,height:1000}});
 const page = await context.newPage();
 await page.route('**/*', route => {
   const { origin } = new URL(route.request().url());
   return ['http://127.0.0.1:18902', 'http://127.0.0.1:18903'].includes(origin) ? route.continue() : route.abort();
 });
 return { browser, page };
};
