import { test, expect } from '@playwright/test';

async function exposeFlutterSemantics(page: import('@playwright/test').Page) {
  const enableAccessibility = page.getByRole('button', { name: /Enable accessibility/i });
  if (await enableAccessibility.isVisible().catch(() => false)) {
    await enableAccessibility.click();
  }
}

test('PhoneK Flutter web app completes startup and renders its home screen', async ({ page }) => {
  const uncaughtErrors: string[] = [];
  page.on('pageerror', (error) => uncaughtErrors.push(error.message));

  const response = await page.goto('/');
  expect(response?.ok()).toBeTruthy();
  await expect(page).toHaveTitle(/PhoneK|فونك|سوق الهواتف/i);
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });
  await exposeFlutterSemantics(page);

  // Flutter Web keeps its semantic tree disabled until the accessibility
  // affordance is activated. Wait for the actual home screen, not a hidden
  // engine host or the animated native-style splash.
  await expect(page.getByText('فونك | PhoneK', { exact: true })).toBeVisible({
    timeout: 20_000,
  });
  expect(uncaughtErrors).toEqual([]);
});

test('PhoneK home screen fits a narrow mobile viewport', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });
  await exposeFlutterSemantics(page);
  await expect(page.getByText('فونك | PhoneK', { exact: true })).toBeVisible({
    timeout: 20_000,
  });

  const viewport = await page.evaluate(() => ({
    width: document.documentElement.clientWidth,
    scrollWidth: document.documentElement.scrollWidth,
  }));
  expect(viewport.scrollWidth).toBeLessThanOrEqual(viewport.width + 1);
});
