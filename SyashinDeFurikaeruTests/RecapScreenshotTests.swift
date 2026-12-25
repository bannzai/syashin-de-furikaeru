import Foundation
import SwiftUI
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// 振り返りの曲を鳴らさない見本。画面を撮る間に音を出さないため
private final class SilentRecapMusicPlayer: RecapMusicPlaying {
    /// 鳴らさない
    func play(volume: Double) {}
    /// 何もしない
    func pause() {}
    /// 何もしない
    func stop() {}
}

/// 振り返りの画面に渡す見せ始めた時刻。now に、tuning で見せる pageIndex のページの動きがちょうど終わった時点になるよう、
/// pageIndex ページ分と、そのページの動きが終わるまでの秒数だけ now より前の時刻を返す
private func recapScreenshotStartDate(pageIndex: Int, now: Date, tuning: RecapTuning) -> Date {
    now.addingTimeInterval(-(Double(pageIndex) * tuning.pageDurationSeconds + recapMotionFinishedSeconds(tuning: tuning)))
}

/// 3,482 枚の見本の振り返りの全部のページを、賞の名前・講評・総評・地名をアプリの画面の言語 (日本語か、それ以外は英語) で書いて返す
@MainActor func localizedSampleRecapPages() async throws -> [any RecapPage] {
    // 3,482: 見本の振り返りの大きさの 1 つ (RecapPageSnapshotTests) で、12 か月すべてに写真があり、全部の種類のページが出る
    let isJapanese = Bundle.main.preferredLocalizations.first == "ja"
    // 賞の名前・講評・総評は PCC が返す文で、アプリは訳さない。撮る画面には、開発者メニューの見本の文 (「見本の賞」) ではなく、画面の言語で書いた例の文を出す
    return try await sampleRecapPages(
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
        // 見本の地名は日本語で書いてあるため、英語の画面には英語の地名を出す。
        // 辞書に無い地名は日本語のまま出す (見本の地名を足した時は、英語の画面に日本語が出て、置き直す前に見て気づけるため)
        placeName: { name in
            isJapanese
                ? name
                : ["鎌倉市": "Kamakura", "金沢市": "Kanazawa", "札幌市": "Sapporo", "台北市": "Taipei", "那覇市": "Naha", "京都市": "Kyoto"][name] ?? name
        }
    )
}

/// pages の pageIndex のページを、動きが終わった時点で止めた振り返りの画面にして撮った、window の大きさの scale 倍のピクセルの画像を返す
@MainActor func recapPlayerScreenshot(pages: [any RecapPage], pageIndex: Int, scale: CGFloat) async throws -> UIImage {
    let tuning = RecapTuning.standard
    // 見せ始めた時刻を前にずらし、すぐ時計を止める (指を置いている間と同じ止め方で、ページを進めない)
    return try await windowScreenshot(
        content: RecapPlayerView(
            pages: pages,
            // 2026: pages を作る sampleRecapPages (RecapPageSnapshotTests) が見本の写真を並べた年。画面の上の「Photo Recap <年>」をページの年と揃える
            year: 2026,
            tuning: tuning,
            musicPlayer: SilentRecapMusicPlayer(),
            initialPauseReasons: [.touching],
            startDate: recapScreenshotStartDate(pageIndex: pageIndex, now: .now, tuning: tuning),
            onClose: {},
            onSelectYearHighlights: { _ in },
            loadSwapChoiceImage: { _ in nil }
        ),
        scale: scale
    )
}

/// content を simulator の window いっぱいに出して撮った画像を返す。
/// 画像は window の大きさの scale 倍のピクセルで、透明の部分を持たない (App Store のスクリーンショットはアルファを持てないため)
@MainActor func windowScreenshot(content: some View, scale: CGFloat) async throws -> UIImage {
    let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
    defer {
        window.rootViewController = nil
        window.isHidden = true
    }
    window.rootViewController = UIHostingController(rootView: content)
    window.makeKeyAndVisible()
    // 1 秒: 画面の出し入れが CI の simulator で反映されるのを待つ見当 (RecapMusicTests と同じく、反映はふつう 1 秒かからない)
    try await Task.sleep(for: .seconds(1))
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = true
    return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
}

/// App Store のスクリーンショット (fastlane/screenshots/<言語>/) と紹介ページの画面の絵 (docs/assets/screens/<言語>/) の元にする、振り返りの画面を撮るテスト。
/// 見本の振り返り (同梱した CC0 の見本の写真) を本物の振り返りの画面 (RecapPlayerView) に出し、simulator の window をそのまま撮る。owner の写真・実在の人の顔は使わない (issue #91・#114)。
/// 書き出し先は一時フォルダの recap-screenshots/<アプリの画面の言語>。CI (ci-test.yml) が日本語と英語でこのテストを流して artifact に上げる
@MainActor
struct RecapScreenshotTests {
    /// 3,482 枚の見本の振り返りの 6 つのページ (撮った枚数・月ごと・行った場所・月のハイライト・殿堂入り・最後の共有のページ) を、
    /// 動きが終わった時の振り返りの画面にして、window の大きさの 3 倍のピクセルの不透明な PNG に書き出す。
    /// CI の simulator (iPhone 17、402 × 874 ポイント) では 1206 × 2622 ピクセルで、App Store の「iPhone with Dynamic Island (medium display)」の大きさ。
    /// 画面が 402 × 874 ポイントでない simulator (make test で選んだほかの機種) では流さない。CI は撮った PNG が言語ごとに 6 枚あることを確かめ、流れなかった時に落ちる
    @Test(
        .enabled("App Store の決まりの大きさ (1206 × 2622) で撮れる、画面が 402 × 874 ポイントの simulator だけで撮る") {
            await MainActor.run {
                UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.bounds.size }.first == CGSize(width: 402, height: 874)
            }
        }
    )
    func writesRecapScreenshots() async throws {
        registerRecapFonts()
        let pages = try await localizedSampleRecapPages()
        // unknown: -testLanguage を付けずに流した時も書き出しを止めず、置き直す時に ja・en のフォルダと見分けられる名前にするため
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-screenshots/\(Bundle.main.preferredLocalizations.first ?? "unknown")")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // ページの並び (RecapPageSnapshotTests の数え方): 0 撮った枚数・1 月ごと・2 行った場所・3〜14 月ごとのハイライト・15 12 選・16 まとめ・17 共有
        #expect(pages.count == 18)
        // 10: 8 月のハイライト (見本でいちばん写真の多い月)。紹介ページの絵の頃から同じページを撮っている
        var pngDataList: [Data] = []
        for screen in [("01-photo-count", 0), ("02-monthly", 1), ("03-places", 2), ("04-highlight", 10), ("05-hall-of-fame", 15), ("06-share", 17)] as [(name: String, pageIndex: Int)] {
            // 3: iPhone 17 の画面の倍率 (402 × 874 ポイントを 1206 × 2622 ピクセルで描く)
            let image = try await recapPlayerScreenshot(pages: pages, pageIndex: screen.pageIndex, scale: 3)
            #expect(image.size.width * image.scale == 1206 && image.size.height * image.scale == 2622, "CI の simulator を iPhone 17 から変えた時は、App Store の決まりの大きさに合うかを確かめ直す")
            let pngData = try #require(image.pngData())
            pngDataList.append(pngData)
            try pngData.write(to: directory.appending(path: "\(screen.name).png"), options: .atomic)
        }
        // 6 枚がどれも別の画面であること。見せ始めた時刻が振り返りの画面に届かないと、6 枚とも最初のページになる
        #expect(Set(pngDataList).count == 6)
    }

    /// 撮るページの番号ごとに、recapScreenshotStartDate から見せ始めた時計が、撮る時刻にそのページの動きが終わった時点を指すこと
    // 0・17: 撮るページの最初と最後で、ページの番号の両端。1: 0 ページの次で、1 ページ分ずらす計算が初めて効くページ。10: 撮るページのうち途中のページ (8 月のハイライト)
    @Test(arguments: [0, 1, 10, 17])
    func screenshotStartDateShowsPageAfterMotion(pageIndex: Int) {
        let tuning = RecapTuning.standard
        // 1_000_000 秒: 実行のたびに時刻で結果を変えないための固定の時刻。17 ページ分引き戻しても十分大きければ値は問わない
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        // 18: writesRecapScreenshots が撮る見本の振り返りのページの数 (同テストの pages.count == 18)
        let position = RecapPlaybackClock(pageCount: 18, startDate: recapScreenshotStartDate(pageIndex: pageIndex, now: now, tuning: tuning))
            .position(now: now, pageDurationSeconds: tuning.pageDurationSeconds)
        #expect(position.pageIndex == pageIndex)
        // 0.000_1 秒: Date を引き戻す計算の浮動小数点の誤差 (1_000_000 秒の Double で 1e-10 秒ほど) は通し、
        // 画面の 1 コマ (120 Hz で約 0.008 秒) より十分小さいため、この差で撮る絵が動きの途中のコマにずれることはない
        #expect(abs(position.elapsedSeconds - recapMotionFinishedSeconds(tuning: tuning)) < 0.000_1)
    }
}
