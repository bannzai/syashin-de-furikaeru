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
        let isJapanese = Bundle.main.preferredLocalizations.first == "ja"
        // 賞の名前・講評・総評は PCC が返す文で、アプリは訳さない。紹介ページには、開発者メニューの見本の文 (「見本の賞」) ではなく、ページの言語で書いた例の文を出す
        let pages = try await sampleRecapPages(
            photoCount: 3_482,
            rewriteEvaluation: { evaluation in
                PhotoEvaluation(
                    assetLocalIdentifier: evaluation.assetLocalIdentifier,
                    score: evaluation.score,
                    awardTitle: isJapanese ? "空までまっすぐ賞" : "Straight to the Sky Award",
                    comment: isJapanese
                        ? "見上げた先の青と、まっすぐ伸びる塔。夏のいちばん暑い日を 1 枚で言い切っている"
                        : "Blue sky overhead and a tower rising straight into it. The hottest day of summer, said in one shot",
                    evaluatedAt: evaluation.evaluatedAt,
                    capturedAt: evaluation.capturedAt
                )
            },
            yearCommentText: isJapanese
                ? sampleRecapYearComment
                : "A year built on detours and late nights. Not one photo went to plan, and every one of them looks like fun",
            // 見本の地名は日本語で書いてあるため、英語のページには英語の地名を出す。
            // 辞書に無い地名は日本語のまま出す (見本の地名を足した時は、英語の画面の絵に日本語が出て、docs/ に置き直す前に見て気づけるため)
            placeName: { name in
                isJapanese
                    ? name
                    : ["鎌倉市": "Kamakura", "金沢市": "Kanazawa", "札幌市": "Sapporo", "台北市": "Taipei", "那覇市": "Naha", "京都市": "Kyoto"][name] ?? name
            }
        )
        var tuning = RecapTuning.standard
        // 1206 × 2622: iPhone 17 の画面 (402 × 874 ポイント) を 3 倍のピクセルにした大きさ。紹介ページの画面の絵の縦横の比 (402:874) と同じ
        tuning.exportPixelWidth = 1206
        tuning.exportPixelHeight = 2622
        // unknown: -testLanguage を付けずに流した時も書き出しを止めず、docs/ に置き直す時に ja・en のフォルダと見分けられる名前にするため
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
