import { test, expect } from '@playwright/test';

test('PhoneK Flutter web shell starts and renders', async ({ page }) => {
  const uncaughtErrors: string[] = [];
  page.on('pageerror', (error) => uncaughtErrors.push(error.message));

  const response = await page.goto('/');
  expect(response?.ok()).toBeTruthy();
  await expect(page).toHaveTitle(/PhoneK|فونك|سوق الهواتف/i);
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });
  await expect(page.locator('flt-glass-pane')).toBeVisible();

  expect(uncaughtErrors).toEqual([]);
});

test('PhoneK web app remains usable at a narrow mobile viewport', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });

  const viewport = await page.evaluate(() => ({
    width: document.documentElement.clientWidth,
    scrollWidth: document.documentElement.scrollWidth,
  }));
  expect(viewport.scrollWidth).toBeLessThanOrEqual(viewport.width + 1);
});
