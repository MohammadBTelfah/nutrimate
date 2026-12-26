// Link-preview images: a photo of the real hero. Run while the site is on :3100 → node scripts/og.mjs
import { chromium } from '@playwright/test';

const browser = await chromium.launch({ channel: process.env.CI ? undefined : 'chrome' });
for (const [lang, path] of [['ar', '/'], ['en', '/en']]) {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 }, reducedMotion: 'reduce' });
  await page.goto(`http://localhost:3100${path}`, { waitUntil: 'networkidle' });
  await page.evaluate(() => {
    for (const el of document.querySelectorAll('.freezer nav, .hero .actions')) el.remove();
    document.querySelector('.hero-grid').style.paddingBlock = '40px';
  });
  await page.screenshot({ path: `public/og-${lang}.png` });
}
await browser.close();
