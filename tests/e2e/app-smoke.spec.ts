import { test, expect } from '@playwright/test';

async function exposeFlutterSemantics(page: import('@playwright/test').Page) {
  // Flutter positions its semantics placeholder outside the visual viewport.
  // Dispatch its native click handler to enable the accessibility tree for assertions.
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) {
    await placeholder.evaluate((element) => (element as HTMLElement).click());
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
  await expect(page.getByText('PhoneK', { exact: true })).toBeVisible({
    timeout: 20_000,
  });
  expect(uncaughtErrors).toEqual([]);
});

test('PhoneK home screen fits mobile, standard, and tablet viewports', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });
  await exposeFlutterSemantics(page);
  await expect(page.getByText('PhoneK', { exact: true })).toBeVisible({
    timeout: 20_000,
  });

  for (const width of [360, 390, 768]) {
    await page.setViewportSize({ width, height: 900 });
    const viewport = await page.evaluate(() => ({
      width: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }));
    expect(viewport.scrollWidth, `horizontal overflow at ${width}px`).toBeLessThanOrEqual(
      viewport.width + 1,
    );
    await expect(page.getByText('PhoneK', { exact: true })).toBeVisible();
  }
});


test('captures home, favorites, and profile in light and dark themes', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  await expect(page.locator('flt-glass-pane')).toBeAttached({ timeout: 45_000 });
  await exposeFlutterSemantics(page);
  await expect(page.getByText('PhoneK', { exact: true })).toBeVisible({
    timeout: 20_000,
  });

  const capture = async (name: string) => {
    await page.screenshot({
      path: `test-results/phonek-${name}.png`,
      fullPage: true,
      animations: 'disabled',
    });
  };

  await capture('home-light');
  await page.getByText('المفضلة', { exact: true }).last().click();
  await expect(page.getByText('المفضلة', { exact: true }).first()).toBeVisible();
  await capture('favorites-light');
  await page.getByText('حسابي', { exact: true }).last().click();
  await expect(page.getByText('مظهر التطبيق', { exact: true })).toBeVisible();
  await capture('profile-light');

  await page.getByText('داكن', { exact: true }).click();
  await expect(page.getByText('مظهر التطبيق', { exact: true })).toBeVisible();
  await capture('profile-dark');

  await page.getByText('الرئيسية', { exact: true }).last().click();
  await expect(page.getByText('PhoneK', { exact: true })).toBeVisible();
  await capture('home-dark');

  await page.getByText('المفضلة', { exact: true }).last().click();
  await capture('favorites-dark');
});
