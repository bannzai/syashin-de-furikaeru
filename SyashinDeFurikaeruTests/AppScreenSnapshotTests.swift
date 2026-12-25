import CoreGraphics
import ImageIO
import SnapshotTesting
import SwiftUI
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// 主要な画面を見本のデータで描き、基準画像 (snapshot-tests/__Snapshots__/app/<アプリの画面の言語>/<画面の名前>.png) と比べるテスト。
/// 基準画像は CI (.github/workflows/snapshot-testing.yml) の simulator で撮ったものだけを使う (機種・OS で描画が変わるため)。同じ workflow が日本語と英語で流す。
/// 描画の違う手元の simulator で落ちないよう、make test と ci-test.yml はこのテストを飛ばす
@MainActor
struct AppScreenSnapshotTests {
    /// image を、アプリの画面の言語の screenName の基準画像と比べ、違う時と基準画像が無い時にテストを失敗させる
    private func expectMatchesBaseline(image: UIImage, screenName: String) throws {
        if let failure = verifySnapshot(
            of: image,
            // 0.98: 人の目で見分けられない色の差 (文字の縁のにじみの揺れ) だけを通す値 (swift-snapshot-testing の perceptualPrecision の説明の「98-99% mimics the precision of the human eye」)。
            // precision は既定 (全部のピクセルが一致) のままにし、小さな文字だけの変化も落とす。
            // scale 1: 1 ポイントを 1 ピクセルで描いた画像を渡すため
            as: .image(perceptualPrecision: 0.98, scale: 1),
            named: screenName,
            snapshotDirectory: URL(filePath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appending(path: "snapshot-tests/__Snapshots__/app/\(try #require(Bundle.main.preferredLocalizations.first))")
                .path(percentEncoded: false),
            testName: "app"
        ) {
            Issue.record("\(screenName): \(failure)")
        }
    }

    /// content を iPhone 17 の画面の大きさで、1 ポイントを 1 ピクセルで描いた画像を返す
    private func screenImage(content: some View) throws -> UIImage {
        // 402 × 874: iPhone 17 の画面の大きさ (ポイント)
        UIImage(cgImage: try #require(renderRecapImage(content: content.frame(width: 402, height: 874), pixelWidth: 402, pixelHeight: 874)))
    }

    /// 最初の画面 (年と束・写真の扱いの札・ボタン 2 つ) が基準画像と一致する
    @Test func homeScreenMatchesBaseline() throws {
        registerRecapFonts()
        try expectMatchesBaseline(
            // 103: iPhone 17 の状態の表示 (59) とナビゲーションバー (44) の高さ
            image: try screenImage(content: HomeScreenSnapshot(topInset: 103, showsContinue: true).environment(\.locale, Locale(identifier: try #require(Bundle.main.preferredLocalizations.first)))),
            screenName: "home"
        )
    }

    /// AI が写真を選ぶのを待つ間の画面が、評価の途中と読み終えた後で基準画像と一致する
    @Test func waitingScreenMatchesBaseline() throws {
        registerRecapFonts()
        let photos = samplePhotoURLs().compactMap { url in
            CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        }
        // 2.5: 写真が流れる途中の時点。3 と 2.5: 待ち始めて 3 秒、読み終えて「できた！」が弾み終えた後 (RecapHomeSnapshotTests と同じ時点)
        for (screenName, elapsedSeconds, finishedElapsedSeconds, progress) in [
            ("waiting", 2.5, nil, 0.5),
            ("waiting-finished", 3, 2.5, 1),
        ] as [(String, Double, Double?, Double)] {
            try expectMatchesBaseline(
                image: try screenImage(
                    content: RecapWaitingContent(
                        elapsedSeconds: elapsedSeconds,
                        finishedElapsedSeconds: finishedElapsedSeconds,
                        flipSeconds: RecapTuning.standard.waitingFlipSeconds,
                        messageSeconds: RecapTuning.standard.waitingMessageSeconds,
                        progress: progress,
                        images: photos,
                        reducesMotion: false
                    )
                    .background(RecapColor.lime.color)
                ),
                screenName: screenName
            )
        }
    }

    /// 振り返りの画面が、種類の違うページごとに基準画像と一致する
    @Test func recapPlayerMatchesBaseline() async throws {
        registerRecapFonts()
        let pages = try await localizedSampleRecapPages()
        // ページの並び: 0 撮った枚数・1 月ごと・2 行った場所・3〜14 月ごとのハイライト・15 12 選・16 まとめ・17 共有
        #expect(pages.count == 18)
        // 10: 8 月のハイライト (RecapScreenshotTests が撮るのと同じページ)
        for (screenName, pageIndex) in [("photo-count", 0), ("monthly", 1), ("places", 2), ("highlight", 10), ("hall-of-fame", 15), ("summary", 16), ("share", 17)] {
            try expectMatchesBaseline(image: try await recapPlayerScreenshot(pages: pages, pageIndex: pageIndex, scale: 1), screenName: "recap-\(screenName)")
        }
    }

    /// PCC を使えない時に出すページが、理由ごとに基準画像と一致する
    @Test func unavailablePageMatchesBaseline() async throws {
        registerRecapFonts()
        for (screenName, reason) in [
            ("device-not-eligible", .deviceNotEligible),
            ("system-not-ready", .systemNotReady),
            ("quota-limit-reached", .quotaLimitReached(resetDate: nil)),
            ("network-failure", .networkFailure),
            ("service-unavailable", .serviceUnavailable),
        ] as [(String, RecapUnavailableReason)] {
            try expectMatchesBaseline(
                image: try await recapPlayerScreenshot(pages: [RecapUnavailablePage(reason: reason)], pageIndex: 0, scale: 1),
                screenName: "unavailable-\(screenName)"
            )
        }
    }

    /// 設定の画面が基準画像と一致する。アプリの版は workflow がビルドの引数で固定する
    @Test func settingsScreenMatchesBaseline() async throws {
        try expectMatchesBaseline(
            image: try await windowScreenshot(
                content: NavigationStack {
                    // 保存先は評価を消す操作でだけ使い、描くだけでは読み書きしない
                    SettingsView(store: .applicationSupport(), year: 2026)
                },
                scale: 1
            ),
            screenName: "settings"
        )
    }
}
