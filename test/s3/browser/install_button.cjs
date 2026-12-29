// Run with the assembled public/vite directory as the argument. No device calls.
const { chromium } = require('playwright')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(process.argv[2])
const manifest = JSON.parse(fs.readFileSync(path.join(root, '.vite/manifest.json')))
const asset = ext => manifest['entrypoints/application.' + ext].file

async function check(browser, locale, width) {
  const page = await browser.newPage({
    viewport: {width, height: 800}, hasTouch: true, isMobile: true,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1'
  })
  const translations = fs.readFileSync('config/locales/zealot/' + locale + '.yml', 'utf8')
  const label = key => translations.match(new RegExp('^      ' + key + ': (.+)$', 'm'))[1]
  const html = `<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
    <link rel="stylesheet" href="/${asset('css')}"><script type="module" src="/${asset('js')}"></script>
    <div class="app-detail" style="padding:32px" data-controller="release-download"
      data-release-download-install-url-value="#install"
      data-release-download-installing-value="<i class='fa-solid fa-spin fa-sync'></i>${label('installing')}"
      data-release-download-installed-value="<i class='fa-solid fa-download'></i>${label('installed')}">
    <div class="action-buttons flex gap-2 my-3">
      <button class="d-btn d-btn-lg d-btn-success hidden" data-action="release-download#install"
        data-release-download-target="installButton"><i class="fa-solid fa-download"></i>${label('install')}</button>
    </div><div class="hidden" data-release-download-target="installIssue">Help</div></div>`
  await page.route('**/*', route => {
    const url = new URL(route.request().url())
    if (url.origin !== 'http://127.0.0.1:18902') return route.abort()
    if (url.pathname === '/') return route.fulfill({contentType: 'text/html', body: html})
    if (url.pathname.startsWith('/assets/')) return route.fulfill({path: path.join(root, url.pathname)})
    return route.abort()
  })
  await page.clock.install()
  await page.goto('http://127.0.0.1:18902/')
  const button = page.locator('button')
  await button.waitFor({timeout: 4000})
  await page.evaluate(() => document.fonts.ready)
  async function verify(key) {
    assert.equal(await button.textContent(), label(key))
    assert.equal(await button.isDisabled(), key === 'installing')
    assert.equal(await button.locator('i').count(), 1)
    assert.equal(await button.locator('i').textContent(), '')
    assert.ok(await button.evaluate(b => {
      const r = b.getBoundingClientRect()
      const range = document.createRange()
      range.selectNodeContents(b.lastChild)
      const text = range.getBoundingClientRect()
      return r.left >= 32 && r.right <= innerWidth - 32 && b.scrollWidth <= b.clientWidth &&
        text.left >= r.left && text.right <= r.right && text.height < 32
    }), locale + width + key)
  }
  await verify('install')
  await button.locator('i').tap()
  assert.ok(page.url().endsWith("#install"))
  await verify('installing')
  await button.evaluate(b => {
    history.replaceState(null, '', '#waiting')
    for (let i = 0; i < 5; i++) b.dispatchEvent(new MouseEvent('click', {bubbles: true}))
  })
  assert.ok(page.url().endsWith('#waiting'))
  await page.clock.fastForward(8100)
  await verify('installed')
  await button.tap()
  assert.ok(page.url().endsWith('#install'))
  await verify('installing')
  await page.clock.fastForward(8100)
  await verify('installed')
  await page.close()
  console.log('PASS', locale, width)
}

;(async () => {
  const browser = await chromium.launch()
  try {
    for (const locale of ['zh-CN', 'en']) {
      for (const width of [320, 375, 414]) await check(browser, locale, width)
    }
  } finally { await browser.close() }
})().catch(error => { console.error(error); process.exitCode = 1 })
