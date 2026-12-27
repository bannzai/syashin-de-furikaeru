import CoreGraphics
import Foundation
import SwiftUI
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

    /// 押せないボタンは、押せるボタンより薄く描く (色を明示したボタンでも、押せない時に押せる時と同じ見た目にならない)
    @Test(arguments: [true, false])
    func capsuleButtonFadesOnlyWhenDisabled(isEnabled: Bool) {
        // (20, 26): 高さ 52 の黒い丸い枠の左端の中で、文字から離れた画素。押せる時は黒 (0x0B)、押せない時は白い背景が透けて明るくなる
        let red = rgbPixel(
            image: renderedTestImage(
                content: Text(verbatim: "A")
                    .modifier(RecapCapsuleButtonLabel(style: .filled))
                    // 200: ボタンの丸い端と文字から離れた画素を読める幅の見当
                    .frame(width: 200)
                    .background(Color.white)
                    .disabled(!isEnabled)
            ),
            x: 20,
            y: 26
        )?.red
        if isEnabled {
            // 0x20: 色の変換の誤差を許す幅。押せない時の 0x80 との間に十分な差を残す
            #expect((red ?? 0xFF) < 0x20)
        } else {
            #expect((red ?? 0) > 0x80)
        }
    }

    /// 講評の行の間は、書体の行の高さに足すとモックの講評の行の高さ (14 × 1.6 = 22.4) になる
    @Test func lineSpacingMakesMockCommentLineHeight() throws {
        registerRecapFonts()
        let spacing = recapLineSpacing(font: .zenKakuGothicNewMedium, size: 14, lineHeightRatio: 1.6)
        #expect(spacing > 0)
        // 0.001: 浮動小数の誤差を許す幅
        #expect(abs(try #require(UIFont(name: RecapFont.zenKakuGothicNewMedium.rawValue, size: 14)).lineHeight + spacing - 22.4) < 0.001)
    }

    /// モックの賞の名前と講評は、モックの画面 (390 × 844) と iPhone 17 (402 × 874) で縮めずに (倍率 1 で) 賞の札に収まる
    @Test func mockAwardTextFitsWithoutShrinking() {
        registerRecapFonts()
        for size in [CGSize(width: 390, height: 844), CGSize(width: 402, height: 874)] {
            #expect(
                monthlyAwardTextHeight(awardTitle: "今年いちばんの寄り道で賞", comment: "目的地より手前の屋台で 3 時間。計画性はゼロなのに全員の顔がいちばんいい。", size: size, scale: 1)
                    <= MonthlyHighlightPage.awardTextArea(size: size).height
            )
        }
    }

    /// モックより長い賞の名前と講評は、倍率 1 では賞の札に収まらず、いちばん小さい倍率なら iPhone 17 (402 × 874) と、札がいちばん低い共有の画像 (1080 × 1920) で収まる
    @Test func longAwardTextFitsAtMinimumScale() {
        registerRecapFonts()
        for size in [CGSize(width: 402, height: 874), CGSize(width: RecapTuning.standard.exportPixelWidth, height: RecapTuning.standard.exportPixelHeight)] {
            #expect(monthlyAwardTextHeight(awardTitle: longAwardTitleSample, comment: longAwardCommentSample, size: size, scale: 1) > MonthlyHighlightPage.awardTextArea(size: size).height)
            #expect(
                monthlyAwardTextHeight(awardTitle: longAwardTitleSample, comment: longAwardCommentSample, size: size, scale: recapAwardTextMinimumScale)
                    <= MonthlyHighlightPage.awardTextArea(size: size).height
            )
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
        let size = recapBigNumberFontSize(finalText: text, maximumSize: maximumSize, width: width)
        let measured = recapBigNumberWidth(text: text, fontSize: size)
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

/// ページの格子の位置・傾きの補間・大きな数字の最後の値・進み具合の線の濃さのテスト
@MainActor
struct RecapPageLayoutTests {
    /// 正方形の格子は、列の数で折り返し、写真の間を空けて並ぶ。列の数が 0 以下の時は 1 列にする
    @Test func squareGridWrapsByColumnCount() {
        // 幅 390・高さ 780 の画面の全幅に、2 列・間 0 で並べると 1 辺 195 ポイント (幅の 0.5・高さの 0.25)
        let size = CGSize(width: 390, height: 780)
        #expect(recapSquareGridCellFrame(index: 0, count: 4, columnCount: 2, originX: 0, originY: 0, width: 1, height: 1, gap: 0, size: size) == CGRect(x: 0, y: 0, width: 0.5, height: 0.25))
        #expect(recapSquareGridCellFrame(index: 1, count: 4, columnCount: 2, originX: 0, originY: 0, width: 1, height: 1, gap: 0, size: size) == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.25))
        #expect(recapSquareGridCellFrame(index: 2, count: 4, columnCount: 2, originX: 0, originY: 0, width: 1, height: 1, gap: 0, size: size) == CGRect(x: 0, y: 0.25, width: 0.5, height: 0.25))
        // 間 10 ポイント (幅 390 の画面ではそのまま 10): 1 辺は (390 - 10) / 2 = 190、2 列目は 200 から
        let gapped = recapSquareGridCellFrame(index: 1, count: 2, columnCount: 2, originX: 0, originY: 0, width: 1, height: 1, gap: 10, size: size)
        #expect(abs(gapped.minX * 390 - 200) < 0.001)
        #expect(abs(gapped.width * 390 - 190) < 0.001)
        #expect(recapSquareGridCellFrame(index: 1, count: 2, columnCount: 0, originX: 0, originY: 0, width: 1, height: 1, gap: 0, size: size) == CGRect(x: 0, y: 0.5, width: 1, height: 0.5))
    }

    /// 段の数が多くて高さに収まらない時は、全部の写真が高さに収まる大きさまで小さくする。収まる時は幅いっぱいの大きさのまま
    @Test func squareGridShrinksToFitHeight() {
        let size = CGSize(width: 390, height: 780)
        // 2 列・8 段 (16 枚) を高さ 0.5 (390 ポイント) に並べると、1 辺は 390 / 8 = 48.75 ポイント
        let last = recapSquareGridCellFrame(index: 15, count: 16, columnCount: 2, originX: 0, originY: 0.1, width: 1, height: 0.5, gap: 0, size: size)
        #expect(abs(last.width * 390 - 48.75) < 0.001)
        #expect(last.maxY <= 0.6 + 0.000_001)
        // 2 列・1 段 (2 枚) は高さ 0.5 に幅いっぱいの 195 ポイントで収まる
        #expect(abs(recapSquareGridCellFrame(index: 0, count: 2, columnCount: 2, originX: 0, originY: 0, width: 1, height: 0.5, gap: 0, size: size).width * 390 - 195) < 0.001)
    }

    /// 縦横比が画面と違う共有の画像 (1080 × 1920) で、12 選の格子が高さに合わせて小さくなった時は、幅のまん中に寄せる (左右の空きが同じ)。
    /// 幅いっぱいに並ぶ iPhone 17 の画面 (402 × 874) では、左の端は格子の範囲の左の端のまま
    @Test func squareGridCentersWhenShrunkToHeight() {
        // 12 選のページの格子 (3 列・高さ 0.575・間 8) と同じ並べ方
        let frames = { (size: CGSize) in (0..<12).map { recapSquareGridCellFrame(index: $0, count: 12, columnCount: 3, originX: recapPageSideInset, originY: 0.3, width: recapPageContentWidth, height: 0.575, gap: 8, size: size) } }
        let shared = frames(CGSize(width: 1080, height: 1920))
        #expect(shared[0].minX > recapPageSideInset + 0.01)
        #expect(abs((shared[0].minX - recapPageSideInset) - (recapPageSideInset + recapPageContentWidth - shared[2].maxX)) < 0.000_001)
        #expect(abs(frames(CGSize(width: 402, height: 874))[0].minX - recapPageSideInset) < 0.000_001)
    }

    /// 段が多くて写真の間だけで高さを超える時 (開発者メニューで 12 選を 180 枚にした時) も、全部の写真が高さに収まる
    @Test func squareGridFitsHeightWithManyRows() {
        // 12 選のページ (3 列・高さ 0.575・間 8) とまとめのページ (4 列・高さ 0.3・間 6) の格子
        for (columnCount, height, gap) in [(3, 0.575, 8.0), (4, 0.3, 6.0)] {
            // 180: 間 8 ポイントで 3 列なら 60 段、間の合計 472 ポイントが高さ 0.575 (448.5 ポイント) を超える枚数
            let frames = (0..<180).map { recapSquareGridCellFrame(index: $0, count: 180, columnCount: columnCount, originX: 0, originY: 0.1, width: 1, height: height, gap: gap, size: CGSize(width: 390, height: 780)) }
            #expect(frames.allSatisfy { $0.maxY <= 0.1 + height + 0.000_001 })
            #expect(frames.allSatisfy { $0.width > 0 })
        }
    }

    /// 数え上がりの途中の数字 (最後の数字より細い数字だけでできた 111,111 に対する 88,888 等) も、最後の数字の桁から決めた大きさで幅に収まる
    @Test func intermediateCountUpValuesFitReservedWidth() {
        registerRecapFonts()
        let width = 402 * 0.888
        // 108: iPhone 17 の高さ 874 での、ページ 1 の数字の枠の高さ (12.4%)
        let size = recapBigNumberFontSize(finalText: 111_111.formatted(), maximumSize: 108, width: width)
        for value in [88_888, 99_999, 100_000, 111_111] {
            #expect(recapBigNumberWidth(text: value.formatted(), fontSize: size) <= width)
        }
        // 区切りの記号は残し、数字だけを置き換える
        #expect(recapReservedNumberText(finalText: "1,234", font: .unboundedBlack).filter { $0 == "," }.count == 1)
        #expect(recapReservedNumberText(finalText: "1,234", font: .unboundedBlack).count == 5)
    }

    /// 切り替わりの途中の傾きは、前後の傾きの間の角度になる
    @Test func interpolatesRotation() {
        let from = RecapHeroElement(id: "panel", kind: .roundedRectangle(cornerRadius: 0), frame: .zero, color: .ink, rotationDegrees: 0)
        let to = RecapHeroElement(id: "panel", kind: .roundedRectangle(cornerRadius: 0), frame: .zero, color: .ink, rotationDegrees: 8)
        #expect(interpolated(from: from, to: to, progress: 0).rotationDegrees == 0)
        #expect(interpolated(from: from, to: to, progress: 0.5).rotationDegrees == 4)
        #expect(interpolated(from: from, to: to, progress: 1).rotationDegrees == 8)
    }

    /// 数え上がりの途中 (0 秒) でも、ページ 1 の大きな数字の最後の値 (文字の大きさを決める値) は写真の枚数のまま
    @Test func bigNumberKeepsFinalValueWhileCountingUp() {
        #expect(
            PhotoCountPage(year: 2026, photoCount: 3_482).heroElements(elapsedSeconds: 0, tuning: .standard).compactMap { element -> [Int]? in
                if case .number(let value, let finalValue, _) = element.kind { return [value, finalValue] }
                return nil
            } == [[0, 3_482]]
        )
    }

    /// 進み具合の線のまだ見ていない部分の濃さは、黒い文字のページで 0.2、白い文字のページで 0.25、青のページで 0.3 (モックの値)
    @Test func progressTrackOpacityFollowsMock() {
        #expect(PhotoCountPage(year: 2026, photoCount: 1).progressTrackOpacity == 0.2)
        #expect(RecapUnavailablePage(reason: .networkFailure).progressTrackOpacity == 0.25)
        #expect(MonthlyPhotoCountPage(year: 2026, monthlyCounts: Array(repeating: 1, count: 12)).progressTrackOpacity == 0.3)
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
        #expect(sampleMonthlyPhotoCounts(photoCount: sampleRecapDefaultPhotoCount) == sampleRecapMonthlyPhotoCounts)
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
    /// 開発者メニューで選べる枚数のうち、どの月にも 5 枚以上の写真がある枚数ごとに確かめる (1 枚は写真が 1 枚だけで重なりようがない)
    @Test(arguments: [sampleRecapDefaultPhotoCount, 3_482, 123_456])
    func sampleRecapShowsDistinctPhotos(photoCount: Int) async throws {
        let photoKindCount = samplePhotoURLs().count
        // 17: 同梱した見本の写真の枚数 (SyashinDeFurikaeru/SamplePhotos)
        #expect(photoKindCount == 17)
        let evaluations = try await sampleRecapEvaluations(photos: SampleRecapPhotoLibrary(photoCount: photoCount).photos(year: 2026, calendar: tokyoCalendar))
        let indexOf = { (evaluation: PhotoEvaluation) in
            samplePhotoIndex(assetLocalIdentifier: evaluation.assetLocalIdentifier, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount), photoKindCount: photoKindCount)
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

    /// 月の番号が範囲の外 (0)・番号が数字でない識別子は割り当てない。その月の枚数が 0 の時も割り当てが決まる (0 で割らない)
    @Test func indexHandlesOutOfRangeMonthAndEmptyMonth() {
        let counts = sampleRecapMonthlyPhotoCounts
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-0-0", monthlyCounts: counts, photoKindCount: 17) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-a-0", monthlyCounts: counts, photoKindCount: 17) == nil)
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-1-b", monthlyCounts: counts, photoKindCount: 17) == nil)
        // 3 月 (月ごとに 7 ずらす) の 0 枚目は 14 番目
        #expect(samplePhotoIndex(assetLocalIdentifier: "sample-3-0", monthlyCounts: Array(repeating: 0, count: 12), photoKindCount: 17) == 14)
    }

    /// 長辺に 0 以下を求めた時は 1 ピクセルの画像を返す
    @Test func loadsOnePixelPhotoForNonPositiveLongEdge() throws {
        let image = try sampleRecapPhotoImage(assetLocalIdentifier: "sample-8-0", monthlyCounts: sampleRecapMonthlyPhotoCounts, longEdgePixels: 0)
        #expect(max(image.width, image.height) == 1)
    }

    /// 開発者メニューで選んだ枚数が、見本の写真ライブラリと写真の読み込みの両方に渡る
    @Test func sampleSourcesUseSelectedPhotoCount() async throws {
        let sources = sampleRecapSources(photoCount: 3_482, placeSet: .mock, unavailableReason: nil, generation: 0, rejectsSaving: false, refusesFirstPhoto: false)
        #expect(await sources.library.photos(year: 2026, calendar: tokyoCalendar).count == 3_482)
        // 8 月の 300 枚目は、3,482 枚の割り振り (8 月 616 枚) では 1 枚目の見本の写真 (富士山。横長 1200 × 800)、
        // 既定の枚数 (8 月 265 枚) では 4 枚目 (正方形 1200 × 1200) になる。横長で読めれば、選んだ枚数で割り当てている
        let image = try await sources.loadImage("sample-8-300", 120)
        #expect(image.width == 120)
        #expect(image.height == 80)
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

/// モックより長い賞の名前 (22 字で、iPhone 17 の札では 2 行になる)。賞の札の文字を縮める確認に使う
let longAwardTitleSample = "今年いちばんの寄り道と夜更かしと食べ過ぎで賞"

/// モックより長い講評 (2 文で約 80 字)。賞の札の文字を縮める確認に使う
let longAwardCommentSample = "目的地より手前の屋台で 3 時間も粘った結果、計画性はゼロなのに全員の顔が今年いちばんいい 1 枚になりました。来年もこの寄り道の才能をどうか大事にしてください。"

/// 月ごとのハイライトの賞の名前と講評を、モックの文字の大きさに scale を掛けて描いた時の高さ (size の座標)。
/// 幅は渡さず、monthlyAwardText が札の内側の幅に固定することに任せる (固定が消えると 1 行の高さになり、長い文が倍率 1 で収まらないことを確かめるテストが落ちる。固定を外した版で CI が落ちることを確かめた)
@MainActor func monthlyAwardTextHeight(awardTitle: String, comment: String, size: CGSize, scale: CGFloat) -> CGFloat {
    var height: CGFloat = 0
    // 画素は読まず、ImageRenderer が中身を並べた大きさだけを使う (描き終わるのを待たないため、issue #35 の時間切れに当たらない)
    ImageRenderer(content: monthlyAwardText(awardTitle: awardTitle, comment: comment, size: size, scale: scale, isTruncatable: false)).render { renderedSize, _ in
        height = renderedSize.height
    }
    return height
}

/// content を 1 ポイント 1 ピクセルで描いた画像。描けない時は nil。
/// ImageRenderer.cgImage は描き終わるのを待つ時間に上限があり、超えると黒い画像を返すため (issue #35)、renderRecapPageImage と同じく用意した CGContext に描く
@MainActor func renderedTestImage(content: some View) -> CGImage? {
    var image: CGImage?
    // 1: 画素の位置をポイントの座標のまま読むため
    ImageRenderer(content: content).render(rasterizationScale: 1) { renderedSize, draw in
        guard
            let context = CGContext(
                data: nil,
                width: Int(renderedSize.width.rounded(.up)),
                height: Int(renderedSize.height.rounded(.up)),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return }
        draw(context)
        image = context.makeImage()
    }
    return image
}

/// 見本の振り返りの流れで作る評価: photos (見本の写真ライブラリの写真) から、見本の中身 (sampleRecapPhotoContentAnalysis) を使って候補を選び、候補の順に見本の評価 (sampleRecapEvaluationContent) を付けたもの。
/// 開発者メニューの見本 (sampleRecapSources) が候補を選ぶ時に返す中身と、PCC の代わりに返す評価と同じものを、テストの中で作る
func sampleRecapEvaluations(photos: [LibraryPhoto]) throws -> [PhotoEvaluation] {
    let photosByIdentifier = Dictionary(uniqueKeysWithValues: photos.map { ($0.localIdentifier, $0) })
    return try selectCandidates(photos: photos, analyses: sampleRecapContentAnalyses(photos: photos), tuning: .standard, year: 2026, calendar: tokyoCalendar).enumerated().map { order, identifier in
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
}

/// photos (見本の写真ライブラリの 2026 年の写真) のうち、中身を見る写真 (contentScanPhotoAssetLocalIdentifiers) に見本の中身 (sampleRecapPhotoContentAnalysis) を付けた、識別子ごとの中身。
/// 開発者メニューの見本 (sampleRecapSources) の analyzePhoto が返すのと同じ中身
func sampleRecapContentAnalyses(photos: [LibraryPhoto]) -> [String: PhotoContentAnalysis] {
    Dictionary(
        uniqueKeysWithValues: contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: .standard, year: 2026, calendar: tokyoCalendar).compactMap { assetLocalIdentifier in
            sampleRecapPhotoContentAnalysis(
                assetLocalIdentifier: assetLocalIdentifier,
                monthlyCounts: monthlyPhotoCounts(photos: photos, year: 2026, calendar: tokyoCalendar),
                photoKindCount: samplePhotoURLs().count
            )
            .map { (assetLocalIdentifier, $0) }
        }
    )
}
