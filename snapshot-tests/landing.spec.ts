import path from 'node:path';

import { expect, test } from '@playwright/test';

// 1280: パソコンの画面の幅の見当。390 × 844: iPhone (iPhone 12〜16 の標準の大きさ) の画面。800 は撮る絵に効かない (ページの全体を撮るため)
for (const [viewportName, viewport] of [
  ['desktop', { width: 1280, height: 800 }],
  ['iphone', { width: 390, height: 844 }],
] as const) {
  test.describe(viewportName, () => {
    test.use({ viewport });
    for (const pageName of ['index', 'en', 'Terms-ja', 'Terms-en', 'PrivacyPolicy-ja', 'PrivacyPolicy-en']) {
      test(`${pageName} の見た目が基準画像と一致する`, async ({ page, baseURL }) => {
        // ../serve: workflow が置く、Jekyll でビルドしたページ (ページは画像・スタイルを GitHub Pages の配信先のパスで指すため、同じパスで返す)。無いファイルを読むとテストが失敗する
        await page.route('**/*', (route) => {
          const url = new URL(route.request().url());
          if (url.origin !== baseURL) {
            throw new Error(`ページが、配信先ではない宛先を読んでいる: ${url}`);
          }
          return route.fulfill({ path: path.join(__dirname, '../serve', decodeURIComponent(url.pathname)) });
        });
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
        const baselineName = `${pageName}-${viewportName}.png`;
        await expect(page).toHaveScreenshot(baselineName, { animations: 'disabled', fullPage: true });
        // 上の比較の既定の許容幅 (threshold 0.2) は、背景 (#0b0b0b) と札 (#17171a) のような近い色の変化を何画素でも見逃すため、許容幅を狭めてもう一度比べる。
        // 0.03: この 2 色の差は約 0.05。4000: 同じページを撮り直した時に、縮小した画像の輪郭の揺れで 0.03 を超えた画素は最大 2118 (run 51815769471 の en-iphone.png)
        await expect(page).toHaveScreenshot(baselineName, { animations: 'disabled', fullPage: true, threshold: 0.03, maxDiffPixels: 4000 });
      });
    }
  });
}
