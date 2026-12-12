import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 紹介ページ (docs/index.md・docs/en.md) に載せる振り返りの画面の絵を、見本の振り返り (同梱した CC0 の見本の写真) から書き出すテスト。
/// 書き出し先は一時フォルダの landing-page-screens/<アプリの画面の言語>。CI (ci-test.yml) が日本語と英語でこのテストを流して artifact に上げ、
/// 縮めた JPEG を docs/assets/screens/<言語>/ に置く。owner の写真・実在の人の顔は使わない (issue #91)
@MainActor
struct LandingPageScreenTests {
    /// 3,482 枚の見本の振り返りの、紹介ページに載せる 7 つのページを、iPhone 17 の画面の大きさ (402 × 874 ポイントの 3 倍) の PNG に書き出す
    @Test func writesLandingPageScreens() async throws {
        registerRecapFonts()
        // 3,482: 見本の振り返りの大きさの 1 つ (RecapPageSnapshotTests) で、12 か月すべてに写真があり、全部の種類のページが出る
        let pages = try await sampleRecapPages(photoCount: 3_482)
        var tuning = RecapTuning.standard
        // 1206 × 2622: iPhone 17 の画面 (402 × 874 ポイント) を 3 倍のピクセルにした大きさ。紹介ページの画面の絵の縦横の比 (402:874) と同じ
        tuning.exportPixelWidth = 1206
        tuning.exportPixelHeight = 2622
        let directory = FileManager.default.temporaryDirectory.appending(path: "landing-page-screens/\(Bundle.main.preferredLocalizations.first ?? "unknown")")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // ページの並び (RecapPageSnapshotTests の数え方): 0 撮った枚数・1 月ごと・2 行った場所・3 一緒に写った人・4〜15 月ごとのハイライト・16 12 選・17 まとめ・18 共有
        #expect(pages.count == 19)
        for landingPage in [("photo-count", 0), ("monthly", 1), ("places", 2), ("people", 3), ("highlight", 11), ("hall-of-fame", 16), ("share", 17)] as [(name: String, index: Int)] {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(page: pages[landingPage.index], tuning: tuning, directory: directory, fileName: "\(landingPage.name).png").path()
                )
            )
        }
    }
}
