import AxeBuilder from '@axe-core/playwright';
import { expect, type Page, test } from '@playwright/test';

const phone = { width: 390, height: 844 };
const smallPhone = { width: 360, height: 640 };
const desktop = { width: 1440, height: 900 };
const langs = [
  { path: '/', lang: 'ar', dir: 'rtl', h1: 'جدولك عالثلاجة', cta: 'نزّل التطبيق لأندرويد' },
  { path: '/en', lang: 'en', dir: 'ltr', h1: 'Your meal plan is on the fridge', cta: 'Download for Android' },
];

const storyReady = (page: Page) => expect(page.locator('html')).toHaveClass(/motion/);

/** Goes to a point of the pinned fridge scene (0 = door closed, 1 = closed again) and waits for the scrub. */
async function fridgeAt(page: Page, progress: number) {
  await page.evaluate((p) => {
    const spacer = document.querySelector('.week .pin-spacer')!;
    const top = spacer.getBoundingClientRect().top + scrollY;
    window.scrollTo({ top: top + (spacer.clientHeight - innerHeight) * p, behavior: 'instant' });
  }, progress);
  await page.waitForTimeout(1200);
}

for (const l of langs) {
  test.describe(l.lang, () => {
    test('language, direction, metadata and no console or CSP errors', async ({ page }) => {
      const errors: string[] = [];
      page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
      page.on('pageerror', (e) => errors.push(String(e)));
      await page.goto(l.path);
      await storyReady(page);
      await expect(page.locator('html')).toHaveAttribute('lang', l.lang);
      await expect(page.locator('html')).toHaveAttribute('dir', l.dir);
      await expect(page.getByRole('heading', { level: 1 })).toContainText(l.h1);
      await expect(page.locator('link[rel=alternate][hreflang=ar]')).toHaveCount(1);
      await expect(page.locator('link[rel=alternate][hreflang=en]')).toHaveCount(1);
      const og = await page.locator('meta[property="og:image"]').getAttribute('content');
      expect((await page.request.get(new URL(og!).pathname)).headers()['content-type']).toBe('image/png');
      expect(errors).toEqual([]);
    });

    for (const [name, viewport] of Object.entries({ phone, desktop })) {
      for (const reducedMotion of ['reduce', 'no-preference'] as const) {
        test(`no accessibility violations: ${name}, motion ${reducedMotion}`, async ({ page }) => {
          await page.emulateMedia({ reducedMotion });
          await page.setViewportSize(viewport);
          await page.goto(l.path);
          if (reducedMotion === 'no-preference') await storyReady(page);
          await page.waitForTimeout(1000);
          expect((await new AxeBuilder({ page }).analyze()).violations).toEqual([]);
        });
      }
    }

    for (const viewport of [{ width: 320, height: 568 }, phone, { width: 844, height: 390 }, { width: 1024, height: 768 }, desktop]) {
      test(`no sideways scroll at ${viewport.width}px`, async ({ page }) => {
        await page.setViewportSize(viewport);
        await page.goto(l.path);
        await storyReady(page);
        for (const at of [0, 0.25, 0.5, 0.75, 1]) {
          const extra = await page.evaluate((p) => {
            window.scrollTo({ top: document.documentElement.scrollHeight * p, behavior: 'instant' });
            return document.documentElement.scrollWidth - document.documentElement.clientWidth;
          }, at);
          expect(extra).toBe(0);
        }
      });
    }

    test('download and GitHub links come from the environment', async ({ page }) => {
      await page.goto(l.path);
      const buttons = page.getByRole('link', { name: l.cta });
      await expect(buttons).toHaveCount(2);
      await expect(buttons.first()).toHaveAttribute('href', 'https://example.com/app.apk');
      await expect(page.locator('a[href="https://github.com/example/app"]')).toHaveCount(1);
    });

    test('empty or unsafe links show no button', async ({ page }) => {
      await page.goto(`http://localhost:3211${l.path}`);
      await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
      await expect(page.locator('.cta')).toHaveCount(0);
      await expect(page.getByRole('link', { name: 'GitHub' })).toHaveCount(0);
      await expect(page.locator('a[href^="javascript"]')).toHaveCount(0);
    });
  });
}

for (const [name, viewport] of Object.entries({ smallPhone, phone, desktop })) {
  test(`the fridge opens, fills seven shelves and closes: ${name}`, async ({ page }) => {
    await page.setViewportSize(viewport);
    await page.goto('/');
    await storyReady(page);
    await fridgeAt(page, 0);
    await expect(page.locator('.door-question')).toBeInViewport();
    await fridgeAt(page, 0.68);
    await expect(page.locator('.door')).toBeHidden();
    const last = page.locator('.shelf').last();
    await expect(last).toBeInViewport({ ratio: 0.9 });
    for (const dish of await last.locator('.dish').all()) await expect(dish).toHaveCSS('opacity', '1');
    await fridgeAt(page, 1);
    await expect(page.locator('.door-paper')).toBeInViewport();
  });
}

test('reduced motion: complete and still', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.goto('/');
  await page.waitForTimeout(1800);
  await expect(page.locator('html')).not.toHaveClass(/motion/);
  await expect(page.locator('.pin-spacer')).toHaveCount(0);
  await expect(page.locator('.door')).toBeHidden();
  await expect(page.locator('.dish')).toHaveCount(21);
  expect(await page.locator('.dish, .phone, .sheet').evaluateAll((els) => els.every((e) => getComputedStyle(e).opacity === '1'))).toBe(true);
  expect(await page.evaluate(() => document.getAnimations().length)).toBe(0);
});

test('every animation is removed when motion is turned off', async ({ page }) => {
  await page.goto('/');
  await storyReady(page);
  await expect(page.locator('.pin-spacer')).toHaveCount(2);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await expect(page.locator('html')).not.toHaveClass(/motion|lenis/);
  await expect(page.locator('.pin-spacer')).toHaveCount(0);
  expect(await page.locator('.dish, .door, .phone').evaluateAll((els) => els.filter((e) => (e as HTMLElement).style.cssText).length)).toBe(0);
});

test.describe('without JavaScript', () => {
  test.use({ javaScriptEnabled: false });
  test('the page is complete', async ({ page }) => {
    await page.goto('/en');
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
    await expect(page.locator('.shelf')).toHaveCount(7);
    await expect(page.locator('.door')).toBeHidden();
  });
});

test('keyboard: skip link first, then every link shows focus', async ({ page }) => {
  await page.goto('/en');
  await page.keyboard.press('Tab');
  const skip = page.getByRole('link', { name: 'Skip to content' });
  await expect(skip).toBeFocused();
  await expect(skip).toBeInViewport();
  await page.keyboard.press('Enter');
  await expect(page.locator('main')).toBeFocused();
  await page.keyboard.press('Tab');
  await expect(page.getByRole('link', { name: 'Download for Android' }).first()).toBeFocused();
  expect(await page.evaluate(() => getComputedStyle(document.activeElement!).outlineStyle)).toBe('solid');
});

test('menu links land on their section', async ({ page }) => {
  await page.setViewportSize(desktop);
  await page.goto('/en');
  await storyReady(page);
  await page.getByRole('navigation').getByRole('link', { name: 'Download' }).click();
  await expect(page.getByRole('heading', { name: /Take the plan with you/ })).toBeInViewport();
  await page.goto('/en#download');
  await expect(page.getByRole('heading', { name: /Take the plan with you/ })).toBeInViewport();
});

test('the mouse wheel reaches the end of the page', async ({ page }) => {
  await page.setViewportSize(desktop);
  await page.goto('/');
  await storyReady(page);
  await page.mouse.move(700, 400);
  for (let i = 0; i < 24; i++) {
    await page.mouse.wheel(0, 500);
    await page.waitForTimeout(60);
  }
  await expect(page.locator('footer')).toBeInViewport();
});

for (const l of [
  { path: '/privacy', home: '/', other: '/en/privacy', h1: 'سياسة الخصوصية', del: 'حذف الحساب والبيانات' },
  { path: '/en/privacy', home: '/en', other: '/privacy', h1: 'Privacy policy', del: 'Deleting your account and data' },
]) {
  test(`privacy policy: ${l.path}`, async ({ page }) => {
    const errors: string[] = [];
    page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
    await page.goto(l.home);
    await expect(page.locator('footer').getByRole('link', { name: l.h1 })).toHaveAttribute('href', l.path);
    for (const viewport of [{ width: 320, height: 568 }, desktop]) {
      await page.setViewportSize(viewport);
      await page.goto(l.path);
      expect(await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)).toBe(0);
      expect((await new AxeBuilder({ page }).analyze()).violations).toEqual([]);
    }
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(l.h1);
    await expect(page.locator('#delete').getByRole('heading')).toHaveText(l.del);
    await expect(page.locator('link[rel=canonical]')).toHaveAttribute('href', new RegExp(`${l.path}$`));
    await expect(page.locator('header nav a')).toHaveAttribute('href', l.other);
    // A real address: people must be able to ask about their data.
    await expect(page.locator('a[href^="mailto:"]')).toHaveText(/^[^@\s]+@[^@\s]+\.[a-z]+$/);
    expect(errors).toEqual([]);
  });
}

test('security headers', async ({ request }) => {
  const one = (await request.get('/')).headers();
  const two = (await request.get('/')).headers();
  expect(one['strict-transport-security']).toContain('max-age=63072000');
  expect(one['x-frame-options']).toBe('DENY');
  expect(one['x-content-type-options']).toBe('nosniff');
  expect(one['x-powered-by']).toBeUndefined();
  expect(one['content-security-policy']).toContain("frame-ancestors 'none'");
  expect(one['content-security-policy']).not.toContain('unsafe');
  expect(one['content-security-policy']).not.toBe(two['content-security-policy']);
});

test('404, robots and sitemap', async ({ page, request }) => {
  expect((await page.goto('/nope'))!.status()).toBe(404);
  await expect(page.getByText('This shelf is empty.')).toBeVisible();
  expect(await (await request.get('/robots.txt')).text()).toContain('Sitemap:');
  expect(await (await request.get('/sitemap.xml')).text()).toContain('/en');
});
