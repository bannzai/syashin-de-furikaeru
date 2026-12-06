import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// モックの style に書かれた色 (#RRGGBB) の一覧。documents/design/mock-2026-12-06/index.html を、このテストのファイルの場所から読む
private func mockHexColors() throws -> Set<String> {
    let html = try String(
        contentsOf: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "documents/design/mock-2026-12-06/index.html"),
        encoding: .utf8
    )
    return Set(
        try NSRegularExpression(pattern: "#([0-9A-Fa-f]{6})\\b").matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { match in
            Range(match.range(at: 1), in: html).map { html[$0].uppercased() }
        }
    )
}

/// color の値を 0xRRGGBB の 6 桁の大文字の 16 進にした文字列
private func hexString(color: RecapColor) -> String {
    String(format: "%02X%02X%02X", Int((color.red * 255).rounded()), Int((color.green * 255).rounded()), Int((color.blue * 255).rounded()))
}

/// 色・書体・大きな数字の大きさの決め方 (RecapStyle.swift) のテスト
@MainActor
struct RecapStyleTests {
    /// アプリの色は、モックの style の色 (issue #34 の完了条件が挙げる値) と同じ値で、どれもモックの index.html に書かれている
    @Test func colorsMatchMockValues() throws {
        let mockColors = try mockHexColors()
        for (color, hex): (RecapColor, String) in [
            (.ink, "0B0B0B"), (.white, "FFFFFF"), (.lime, "C6F432"), (.blue, "2B2BF0"), (.pink, "FF3EA5"), (.lavender, "C4A8FF"),
            (.green, "3EE651"), (.orange, "FF6A1F"), (.yellow, "FFD23E"), (.teal, "19C2C2"), (.card, "17171A"),
        ] {
            #expect(hexString(color: color) == hex)
            #expect(mockColors.contains(hex))
        }
    }

    /// 同梱した 3 つの書体は、登録すると PostScript 名で引ける。2 回登録しても引けるまま (起動のたびと、テストから何度呼んでも同じ状態)
    @Test func bundledFontsAreRegisteredByPostScriptName() {
        registerRecapFonts()
        registerRecapFonts()
        for recapFont in RecapFont.allCases {
            #expect(Bundle.main.url(forResource: recapFont.rawValue, withExtension: "ttf") != nil)
            #expect(UIFont(name: recapFont.rawValue, size: 12)?.fontName == recapFont.rawValue)
        }
    }

    /// 1 枚・3,482 枚・123,456 枚のどれでも、ページ 1 の数字の幅 (iPhone 17 の画面の幅 402 の 88.8%) に収まる大きさになる。
    /// 収まる時 (1 枚) は最大の大きさのまま、収まらない時は小さくする
    @Test(arguments: [1, 3_482, 123_456])
    func photoCountFitsPageWidth(photoCount: Int) {
        registerRecapFonts()
        let width = 402 * 0.888
        // 108: iPhone 17 の高さ 874 での、ページ 1 の数字の枠の高さ (12.4%)
        let maximumSize: CGFloat = 108
        let text = photoCount.formatted()
        let size = recapFittingFontSize(text: text, font: .unboundedBlack, maximumSize: maximumSize, kerningRatio: recapBigNumberKerningRatio, width: width)
        let measured = recapTextWidth(text: text, font: .unboundedBlack, size: size, kerning: size * recapBigNumberKerningRatio)
        #expect(measured > 0)
        #expect(measured <= width)
        #expect(size <= maximumSize)
        if photoCount == 1 {
            #expect(size == maximumSize)
        } else {
            #expect(size < maximumSize)
        }
    }
}

/// 開発者メニューの見本の写真の枚数と、見本の写真の割り当てのテスト
struct SamplePhotoTests {
    /// 割り振った月ごとの枚数の合計は、求めた枚数と同じ。既定の枚数は見本の月ごとの枚数そのものになり、0 以下は全部の月が 0
    @Test func monthlyCountsSumToRequestedCount() {
        for photoCount in [1, 2, 3_482, 123_456] {
            let counts = sampleMonthlyPhotoCounts(photoCount: photoCount)
            #expect(counts.count == 12)
            #expect(counts.reduce(0, +) == photoCount)
        }
        #expect(sampleMonthlyPhotoCounts(photoCount: sampleRecapMonthlyPhotoCounts.reduce(0, +)) == sampleRecapMonthlyPhotoCounts)
        #expect(sampleMonthlyPhotoCounts(photoCount: 0) == Array(repeating: 0, count: 12))
        #expect(sampleMonthlyPhotoCounts(photoCount: -3) == Array(repeating: 0, count: 12))
        // 1 枚は、割った余りがいちばん大きい月 (いちばん多い 8 月) に入る
        #expect(sampleMonthlyPhotoCounts(photoCount: 1)[7] == 1)
    }

    /// 見本の写真ライブラリは、1 枚でも 123,456 枚でも、その枚数の写真を振り返る年の中に返す (撮影日時が年や月の外へ出ない)
    @Test(arguments: [1, 123_456])
    func libraryReturnsRequestedCountWithinYear(photoCount: Int) async {
        let photos = await SampleRecapPhotoLibrary(photoCount: photoCount).photos(year: 2026, calendar: tokyoCalendar)
        #expect(photos.count == photoCount)
        #expect(monthlyPhotoCounts(photos: photos, year: 2026, calendar: tokyoCalendar) == sampleMonthlyPhotoCounts(photoCount: photoCount))
    }

    /// 識別子が見本の形でない時と、写真の種類が 0 の時は割り当てない
    @Test func indexIsNilForNonSampleIdentifiers() {
        let counts = sampleRecapMonthlyPhotoCounts
        #expect(samplePhotoIndex(assetLocalIdentifier: "photo-1-0", monthlyCounts: counts, photoKindCount: 17) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-13-0", monthlyCounts: counts, photoKindCount: 17) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-1", monthlyCounts: counts, photoKindCount: 17) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-1-0", monthlyCounts: counts, photoKindCount: 0) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-1-0", monthlyCounts: counts, photoKindCount: 17) != nil)
    }

    /// 見本の振り返りの流れ (見本の写真ライブラリ → 候補を選ぶ → 見本の評価を候補の順に返す → 月ごとのハイライトと 12 選) で、
    /// 12 選の写真どうしと、同じ月のハイライトの写真どうしに、同じ見本の写真が出ない
    @Test func sampleRecapShowsDistinctPhotos() async throws {
        let photoKindCount = samplePhotoURLs().count
        // 17: 同梱した見本の写真の枚数 (SyashinDeFurikaeru/SamplePhotos)
        #expect(photoKindCount == 17)
        let photos = await SampleRecapPhotoLibrary().photos(year: 2026, calendar: tokyoCalendar)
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
        let indexOf = { (evaluation: PhotoEvaluation) in
            samplePhotoIndex(assetLocalIdentifier: evaluation.assetLocalIdentifier, monthlyCounts: sampleRecapMonthlyPhotoCounts, photoKindCount: photoKindCount)
        }
        let yearIndexes = yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: RecapTuning.standard.highlightCount).compactMap(indexOf)
        #expect(yearIndexes.count == RecapTuning.standard.highlightCount)
        #expect(Set(yearIndexes).count == yearIndexes.count)
        for month in monthlyHighlights(evaluations: evaluations, monthlyHighlightCount: RecapTuning.standard.monthlyHighlightCount, calendar: tokyoCalendar) {
            let monthIndexes = month.compactMap(indexOf)
            #expect(monthIndexes.count == RecapTuning.standard.monthlyHighlightCount)
            #expect(Set(monthIndexes).count == monthIndexes.count)
        }
    }

    /// 見本の写真は、求めた長辺を超えない大きさで読める。見本の形でない識別子は写真が無いエラーになる
    @Test func loadsBundledPhotoWithinLongEdge() throws {
        let image = try sampleRecapPhotoImage(assetLocalIdentifier: "sample-8-0", monthlyCounts: sampleRecapMonthlyPhotoCounts, longEdgePixels: 300)
        #expect(max(image.width, image.height) <= 300)
        #expect(max(image.width, image.height) > 0)
        #expect(throws: PhotoImageLoadingError.assetNotFound) {
            try sampleRecapPhotoImage(assetLocalIdentifier: "photo-1", monthlyCounts: sampleRecapMonthlyPhotoCounts, longEdgePixels: 300)
        }
    }
}
