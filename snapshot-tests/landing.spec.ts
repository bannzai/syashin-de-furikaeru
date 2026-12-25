import { expect, test } from '@playwright/test';

// 1280: パソコンの画面の幅の見当。390 × 844: iPhone (iPhone 12〜16 の標準の大きさ) の画面。800 は撮る絵に効かない (ページの全体を撮るため)
for (const [viewportName, viewport] of [
  ['desktop', { width: 1280, height: 800 }],
  ['iphone', { width: 390, height: 844 }],
] as const) {
  test.describe(viewportName, () => {
    test.use({ viewport });
    for (const pageName of ['index', 'en', 'Terms-ja', 'Terms-en', 'PrivacyPolicy-ja', 'PrivacyPolicy-en']) {
      test(`${pageName} の見た目が基準画像と一致する`, async ({ page }) => {
        await page.goto(`/syashin-de-furikaeru/${pageName}.html`);
        // 画面の外の画像は loading="lazy" で読み込まれないため、すぐ読み込む指定に変えて、全部の画像と書体を読み終えてから撮る
        await page.evaluate(async () => {
          await Promise.all(
            Array.from(document.images, (image) => {
              image.loading = 'eager';
              return image.decode();
            }),
          );
          await document.fonts.ready;
        });
        await expect(page).toHaveScreenshot(`${pageName}-${viewportName}.png`, { animations: 'disabled', fullPage: true });
      });
    }
  });
}
