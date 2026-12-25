import { defineConfig } from '@playwright/test';

/**
 * 紹介ページと規約のページの snapshot テストの Playwright の設定。
 * 基準画像のパスに OS・ブラウザ名を含めないのは、CI (.github/workflows/snapshot-testing.yml) のコンテナで撮ったものだけを使うため。
 */
export default defineConfig({
  testDir: '.',
  outputDir: 'test-results',
  snapshotPathTemplate: '{testDir}/__Snapshots__/landing/{arg}{ext}',
  reporter: 'list',
  use: {
    // 8000: ci-docs.yml が紹介ページを配るのと同じポート
    baseURL: 'http://127.0.0.1:8000',
    browserName: 'chromium',
  },
  webServer: {
    // serve/syashin-de-furikaeru は workflow が置く、Jekyll でビルドしたページ (ページは画像・スタイルを GitHub Pages の配信先のパスで指すため、同じパスで配る)
    command: 'python3 -m http.server 8000 --bind 127.0.0.1 --directory ../serve',
    url: 'http://127.0.0.1:8000/syashin-de-furikaeru/index.html',
    reuseExistingServer: false,
  },
});
