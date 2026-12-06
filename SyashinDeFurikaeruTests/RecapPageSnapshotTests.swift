import CoreGraphics
import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 見本の振り返り (見本の写真ライブラリ・見本の評価・同梱した見本の写真) の全部のページを、iPhone 17 の画面の大きさ (402 × 874 ポイントの 3 倍) の PNG に書き出すテスト。
/// 書き出した画像は CI (ci-test.yml) が artifact に上げ、見た目をモックと見比べるのに使う。
/// simtunnel の simulator では、振り返りの画面が動き続けるため WebDriverAgent のスクリーンショットが待ちきれず撮れなかった (issue #34 の検証の記録)
@MainActor
struct RecapPageSnapshotTests {
    /// 1 枚・3,482 枚・123,456 枚の見本で、どのページも書き出せる。書き出し先は一時フォルダの recap-page-snapshots
    @Test(arguments: [1, 3_482, 123_456])
    func writesEverySamplePage(photoCount: Int) async throws {
        registerRecapFonts()
        let photos = await SampleRecapPhotoLibrary(photoCount: photoCount).photos(year: 2026, calendar: tokyoCalendar)
        let photosByIdentifier = Dictionary(uniqueKeysWithValues: photos.map { ($0.localIdentifier, $0) })
        let evaluations = try selectCandidates(photos: photos, tuning: .standard, year: 2026, calendar: tokyoCalendar).enumerated().map { order, identifier in
            let content = sampleRecapEvaluationContent(order: order)
            return PhotoEvaluation(
                assetLocalIdentifier: identifier,
                score: content.score,
                awardTitle: content.awardTitle,
                comment: content.comment,
                evaluatedAt: .now,
                capturedAt: try #require(photosByIdentifier[identifier]).creationDate
            )
        }
        let pages = recapPages(
            year: 2026,
            photos: photos,
            calendar: tokyoCalendar,
            yearEvaluations: YearEvaluations(
                year: 2026,
                evaluations: evaluations,
                selectedHighlightAssetLocalIdentifiers: nil,
                yearComment: YearComment(
                    text: "寄り道と夜更かしで出来た 1 年。予定どおりの写真は 1 枚もないのに全部ちゃんと楽しそう。",
                    highlightAssetLocalIdentifiers: yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: RecapTuning.standard.highlightCount).map(\.assetLocalIdentifier),
                    requestedAt: .now
                )
            ),
            unavailableReason: nil,
            photoImages: Dictionary(
                uniqueKeysWithValues: try evaluations.map { ($0.assetLocalIdentifier, try sampleRecapPhotoImage(assetLocalIdentifier: $0.assetLocalIdentifier, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount), longEdgePixels: 600)) }
            ),
            tuning: .standard
        )
        var tuning = RecapTuning.standard
        // 1206 × 2622: iPhone 17 の画面 (402 × 874 ポイント) を 3 倍のピクセルにした大きさ。simtunnel の simulator と同じ機種
        tuning.exportPixelWidth = 1206
        tuning.exportPixelHeight = 2622
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // 2 (ページ 1・2) + 写真のある月の数 (月ごとのハイライト) + 3 (12 選・まとめ・共有)。1 枚の時は 1 か月、ほかは 12 か月
        #expect(pages.count == (photoCount == 1 ? 6 : 17))
        for (index, page) in pages.enumerated() {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(page: page, tuning: tuning, directory: directory, fileName: String(format: "recap-page-%06d-%02d.png", photoCount, index + 1)).path()
                )
            )
        }
    }
}
