// Headless screenshots. Usage: node shots.js '<json list>'   each item: {url, out, wait?, full?, click?}
const { chromium } = require('playwright');
(async () => {
  const items = JSON.parse(process.argv[2]);
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 1600, height: 1000 }, locale: 'en-US', timezoneId: 'UTC' });
  for (const it of items) {
    const page = await context.newPage();
    await page.goto(it.url, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.waitForLoadState('networkidle').catch(() => {});
    if (it.click) await page.click(it.click).catch(() => {});
    await page.waitForTimeout(it.wait || 4000);
    await page.screenshot({ path: `/out/${it.out}`, fullPage: !!it.full });
    console.log('saved', it.out);
    await page.close();
  }
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
