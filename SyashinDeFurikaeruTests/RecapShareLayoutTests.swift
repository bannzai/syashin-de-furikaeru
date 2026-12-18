import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// count 枚の 12 選を持つ最後のページ。count が 0 の時は 12 選が無い。photoImage は 0 から数えた番号の写真の画像を返す
private func sharePage(
    highlightCount count: Int,
    monthlyCounts: [Int] = sampleRecapMonthlyPhotoCounts,
    // どの写真が描かれたかを見ないテストでは、全部が同じ緑の画像で足りるため
    photoImage: (Int) -> CGImage = { _ in solidImage(width: 40, height: 40) }
) -> ShareSummaryPage {
    let highlights = (0..<count).map { index in
        PhotoEvaluation(
            assetLocalIdentifier: "photo-\(index)",
            score: 100 - index,
            awardTitle: "賞",
            comment: "講評",
            evaluatedAt: .distantPast,
            capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: index % 12 + 1, day: 10, hour: 12))!
        )
    }
    return ShareSummaryPage(
        year: 2026,
        photoCount: monthlyCounts.reduce(0, +),
        monthlyCounts: monthlyCounts,
        placeCount: 6,
        highlights: highlights,
        photoImages: Dictionary(uniqueKeysWithValues: highlights.enumerated().map { ($0.element.assetLocalIdentifier, photoImage($0.offset)) })
    )
}

/// width × height ピクセルの、color 一色の画像
private func solidImage(
    width: Int,
    height: Int,
    // 0x3EE651: 共有の形の地と文字のどの色とも違う緑
    color: CGColor = CGColor(srgbRed: 0x3E / 255, green: 0xE6 / 255, blue: 0x51 / 255, alpha: 1)
) -> CGImage {
    let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(color)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

/// 番号 index (0〜11) ごとに違う一色の、1 辺 40 ピクセルの画像。書き出した画像の画素から、どの写真が描かれたかを numberedImageIndex で読み取るのに使う
private func numberedImage(index: Int) -> CGImage {
    // 20: 隣の番号と、色の空間の変換のずれでは取り違えない差。0・200: 地と文字の色と、その色との境目の混ざった色に無い組み合わせ
    solidImage(width: 40, height: 40, color: CGColor(srgbRed: CGFloat(index * 20) / 255, green: 0, blue: 200 / 255, alpha: 1))
}

/// pixel が numberedImage の色なら、その番号。違う色の時と pixel が nil の時は nil
private func numberedImageIndex(pixel: (red: UInt8, green: UInt8, blue: UInt8)?) -> Int? {
    // 2: 色の空間の変換で 1 段ずれても同じ色と見なす幅
    guard let pixel, pixel.green <= 2, abs(Int(pixel.blue) - 200) <= 2 else { return nil }
    return (0..<12).first { abs(Int(pixel.red) - $0 * 20) <= 2 }
}

/// 最後のページの、まとめの画像の形 (RecapShareLayout) と書き出しのテスト
@MainActor
struct RecapShareLayoutTests {
    /// 形は 9 種で、写真が主役の形 8 種と説明的な形 (numbers) 1 種がある (issue #88 の「やること」)
    @Test func hasEightPhotoLayoutsAndOneDescriptiveLayout() {
        #expect(RecapShareLayout.allCases.count == 9)
        #expect(RecapShareLayout.allCases.contains(.numbers))
    }

    /// 画像の大きさは、横が書き出す画像の横 (1080) で、縦は形の比 (4:5・9:16) から決まる
    @Test func pixelSizeFollowsAspectRatio() {
        #expect(recapShareImagePixelSize(layout: .grid, tuning: .standard) == (1080, 1350))
        #expect(recapShareImagePixelSize(layout: .mosaic, tuning: .standard) == (1080, 1350))
        #expect(recapShareImagePixelSize(layout: .spotlight, tuning: .standard) == (1080, 1350))
        #expect(recapShareImagePixelSize(layout: .film, tuning: .standard) == (1080, 1920))
        #expect(recapShareImagePixelSize(layout: .numbers, tuning: .standard) == (1080, 1920))
    }

    /// 書き出す画像の横を 0 以下にしても、1 ピクセル以上の大きさになる (開発者メニューで書き出す大きさを 0 にした時に描けなくならないため)
    @Test func pixelSizeIsAtLeastOnePixel() {
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 0
        #expect(recapShareImagePixelSize(layout: .film, tuning: tuning) == (1, 2))
        tuning.exportPixelWidth = -10
        #expect(recapShareImagePixelSize(layout: .grid, tuning: tuning) == (1, 1))
    }

    /// 形を見せる場所に収めた大きさは、形の比を保ち、場所からはみ出さず、縦か横のどちらかが場所いっぱいになる
    @Test func fittedSizeKeepsRatioInsideArea() {
        let area = CGSize(width: 360, height: 480)
        for layout in RecapShareLayout.allCases {
            let fitted = recapShareLayoutFittedSize(layout: layout, areaSize: area)
            #expect(fitted.width <= area.width + 0.001 && fitted.height <= area.height + 0.001)
            #expect(abs(fitted.width - area.width) < 0.001 || abs(fitted.height - area.height) < 0.001)
            #expect(abs(fitted.width / fitted.height - layout.aspectRatio.width / layout.aspectRatio.height) < 0.001)
        }
        #expect(recapShareLayoutFittedSize(layout: .film, areaSize: .zero) == .zero)
    }

    /// まん中の切り抜きは、横長の画像は左右を、縦長の画像は上下を切り、求めた比の画像になる
    @Test func centerCropKeepsRequestedRatio() throws {
        let wide = try #require(recapCenterCroppedImage(image: solidImage(width: 300, height: 100), aspectRatio: 1))
        #expect((wide.width, wide.height) == (100, 100))
        let tall = try #require(recapCenterCroppedImage(image: solidImage(width: 100, height: 300), aspectRatio: 1))
        #expect((tall.width, tall.height) == (100, 100))
        let portrait = try #require(recapCenterCroppedImage(image: solidImage(width: 400, height: 400), aspectRatio: 0.5))
        #expect((portrait.width, portrait.height) == (200, 400))
    }

    /// どの形も、12 選が 0 枚・1 枚・12 枚・20 枚 (開発者メニューで 12 選を増やした時) のどれでも、形の大きさの画像に描け、真っ黒でも 1 色だけでもない
    /// (書き出しが描き終わるのを待ちきれずに真っ黒な画像になったことがあるため。RecapFrameView の傾きのコメント)
    @Test(arguments: [0, 1, 12, 20])
    func everyLayoutRendersAtItsSize(highlightCount: Int) throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        // 270: 1080 の 4 分の 1。描く画素を減らしてテストの時間を抑え、形の中の位置の計算は同じに通る
        tuning.exportPixelWidth = 270
        for layout in RecapShareLayout.allCases {
            let image = try #require(renderRecapShareImage(layout: layout, page: sharePage(highlightCount: highlightCount), includesPlaces: true, tuning: tuning))
            let expected = recapShareImagePixelSize(layout: layout, tuning: tuning)
            #expect((image.width, image.height) == (expected.width, expected.height), "\(layout)")
            let samples = (1...9).flatMap { row in (1...9).map { column in (column * image.width / 10, row * image.height / 10) } }.compactMap { rgbPixel(image: image, x: $0.0, y: $0.1) }
            #expect(Set(samples.map { "\($0.red)-\($0.green)-\($0.blue)" }).count > 1, "\(layout)")
            #expect(!samples.allSatisfy { $0.red < 16 && $0.green < 16 && $0.blue < 16 }, "\(layout)")
        }
    }

    /// 斜めに重ねた束 (printPile) は、いちばん上の写真のまん中に写真が描かれる (傾けた写真が書き出しで黒くならない)
    @Test func printPileDrawsRotatedPhotos() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 540
        // (270, 300): 横 1080 の画像の (540, 600) を 540 の画像に半分にした位置。いちばん上の 1 枚目の束 (中心 (540, 700)) の写真 (中心から上に 286 ピクセルの所から 472 ピクセル) の中
        let pixel = try #require(rgbPixel(image: renderRecapShareImage(layout: .printPile, page: sharePage(highlightCount: 12), includesPlaces: true, tuning: tuning), x: 270, y: 300))
        // 2: 色の空間の変換で 1 段ずれても同じ緑と見なす幅
        #expect(abs(Int(pixel.red) - 0x3E) <= 2 && abs(Int(pixel.green) - 0xE6) <= 2 && abs(Int(pixel.blue) - 0x51) <= 2)
    }

    /// 説明的な形 (numbers) は、どの月も 0 枚の時もいちばん撮った月の札が描ける
    @Test func numbersLayoutRendersWithoutPhotos() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 270
        #expect(renderRecapShareImage(layout: .numbers, page: sharePage(highlightCount: 0, monthlyCounts: Array(repeating: 0, count: 12)), includesPlaces: true, tuning: tuning) != nil)
    }

    /// 形の名前に「AI」の言葉が入らない (共有する画像と最後のページに AI の言葉を出さない。issue #88)
    @Test func layoutNamesDoNotSayAI() {
        for locale in [Locale(identifier: "en"), Locale(identifier: "ja")] {
            for layout in RecapShareLayout.allCases {
                var name = layout.name
                name.locale = locale
                #expect(!String(localized: name).contains("AI"), "\(layout)")
            }
        }
    }

    /// 書き出した PNG は、形の大きさで directory に置かれ、同じ名前で書き直すと上書きされる
    @Test func writesPNGAndOverwrites() throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 60
        _ = try writeRecapShareImage(layout: .grid, page: sharePage(highlightCount: 3), includesPlaces: true, tuning: tuning, directory: directory, fileName: "share.png")
        // #require の中に #require を書くとマクロの展開が入れ子になりビルドできないため、画像のファイルを先に開く
        let source = try #require(CGImageSourceCreateWithURL(writeRecapShareImage(layout: .film, page: sharePage(highlightCount: 3), includesPlaces: true, tuning: tuning, directory: directory, fileName: "share.png") as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect((image.width, image.height) == (60, 107))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()) == ["share.png"])
    }

    /// 最後のページの札の中の共有する画像は、iPhone 17 (402×874 ポイント) で 4:5 の形が画面の幅の 85% 以上を、縦長 9:16 の形も 70% 以上を使う
    /// (owner の指摘「まだ真ん中が狭い」。4:5 は影と縁と白いふちを残した画面の幅で、9:16 は見出しと名前の行とボタンを残した高さで決まる)。
    /// どの形も、札とずらした影を合わせた塊が形を見せる場所からはみ出さず、画像は比を保ち、札の四方には、黒い縁と白いふちを合わせた太さ (どちらも 0 より太い) が同じだけ付く
    @Test(arguments: RecapShareLayout.allCases)
    func previewImageUsesMostOfScreenWidth(layout: RecapShareLayout) {
        let screenSize = CGSize(width: 402, height: 874)
        let imageSize = recapSharePreviewImageSize(layout: layout, screenSize: screenSize)
        let cardSize = recapSharePreviewCardSize(layout: layout, screenSize: screenSize)
        #expect(imageSize.width / screenSize.width >= (layout.aspectRatio.height / layout.aspectRatio.width > 1.5 ? 0.7 : 0.85))
        #expect(cardSize.width + recapScaled(mockPoints: recapSharePreviewShadowOffset.width, size: screenSize) <= ShareSummaryPage.previewFrame.width * screenSize.width + 0.001)
        #expect(cardSize.height + recapScaled(mockPoints: recapSharePreviewShadowOffset.height, size: screenSize) <= ShareSummaryPage.previewFrame.height * screenSize.height + 0.001)
        #expect(abs(imageSize.width / imageSize.height - layout.aspectRatio.width / layout.aspectRatio.height) < 0.001)
        #expect(recapSharePreviewBorderWidth > 0 && recapSharePreviewWhiteRimWidth > 0)
        #expect(abs((cardSize.width - imageSize.width) - recapScaled(mockPoints: (recapSharePreviewBorderWidth + recapSharePreviewWhiteRimWidth) * 2, size: screenSize)) < 0.001)
        #expect(abs((cardSize.height - imageSize.height) - recapScaled(mockPoints: (recapSharePreviewBorderWidth + recapSharePreviewWhiteRimWidth) * 2, size: screenSize)) < 0.001)
    }

    /// 最後のページを開いた時に見せる形は点の並びの先頭で、iPhone 17 で札の面積がいちばん大きい比の形 (Carbon の見た目のレビューの指摘「最初の grid が寂しい」)
    @Test func firstLayoutIsLargestAtFirstDot() {
        let screenSize = CGSize(width: 402, height: 874)
        let firstCardSize = recapSharePreviewCardSize(layout: ShareSummaryPage.firstLayout, screenSize: screenSize)
        #expect(RecapShareLayout.allCases.map { recapSharePreviewCardSize(layout: $0, screenSize: screenSize) }.allSatisfy { $0.width * $0.height <= firstCardSize.width * firstCardSize.height + 0.001 })
        #expect(RecapShareLayout.allCases.first == ShareSummaryPage.firstLayout)
    }

    /// どの形も縦長 (縦が横の 1.25 倍以上) で、正方形と横長の形が無い。正方形の札は最後のページで上下に無地の地が大きく空き、寂しく見えたため (owner の指摘「ぽつんとして寂しい」)
    @Test(arguments: RecapShareLayout.allCases)
    func layoutIsPortrait(layout: RecapShareLayout) {
        #expect(layout.aspectRatio.height / layout.aspectRatio.width >= 1.25)
    }

    /// 縦長 9:16 の形は、画像の四隅 (地の色) が最後のページの橙と違う色になる (橙の地では札がページに溶け、寂しく見えたため。Carbon の見た目のレビューの指摘)
    @Test(arguments: RecapShareLayout.allCases.filter { $0.aspectRatio.height / $0.aspectRatio.width > 1.5 })
    func tallLayoutBackgroundDiffersFromPage(layout: RecapShareLayout) throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 270
        let image = try #require(renderRecapShareImage(layout: layout, page: sharePage(highlightCount: 12), includesPlaces: true, tuning: tuning))
        for (x, y) in [(2, 2), (image.width - 3, 2), (2, image.height - 3), (image.width - 3, image.height - 3)] {
            let pixel = try #require(rgbPixel(image: image, x: x, y: y))
            // 橙 (0xFF6A1F) と、赤・緑・青のどれかが 40 以上違う。40: 見て別の色と分かる差の見当
            #expect(abs(Int(pixel.red) - 0xFF) >= 40 || abs(Int(pixel.green) - 0x6A) >= 40 || abs(Int(pixel.blue) - 0x1F) >= 40, "(\(x), \(y))")
        }
    }

    /// フィルムの帯には、上から 1〜4 枚目の写真が 1 枚ずつ並ぶ (5 枚では写真の上下が切れたため)
    @Test func filmShowsFirstFourPhotosInOrder() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 270
        let image = try #require(renderRecapShareImage(layout: .film, page: sharePage(highlightCount: 12, photoImage: numberedImage), includesPlaces: true, tuning: tuning))
        var photoIndexes: [Int] = []
        for y in 0..<image.height {
            guard let photoIndex = numberedImageIndex(pixel: rgbPixel(image: image, x: image.width / 2, y: y)), photoIndexes.last != photoIndex else { continue }
            photoIndexes.append(photoIndex)
        }
        #expect(photoIndexes == [0, 1, 2, 3])
    }

    /// でっかい年は、左上・右上・左下・右下の数字に 1〜4 枚目の写真が 1 枚ずつ入る
    @Test func bigYearShowsOnePhotoPerDigit() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 270
        let image = try #require(renderRecapShareImage(layout: .bigYear, page: sharePage(highlightCount: 12, photoImage: numberedImage), includesPlaces: true, tuning: tuning))
        // 135・157: 横 1080 の画像で、左右の数字の間のまん中 (540) と、上下の段の間のまん中 (630) を 4 分の 1 にした位置
        for (photoIndex, area) in [(0..<135, 0..<157), (135..<270, 0..<157), (0..<135, 158..<310), (135..<270, 158..<310)].enumerated() {
            // 5: 数字の線 (太さ 20 ピクセル以上) を必ず通る間隔
            #expect(
                Set(
                    stride(from: area.0.lowerBound, to: area.0.upperBound, by: 5).flatMap { x in
                        stride(from: area.1.lowerBound, to: area.1.upperBound, by: 5).compactMap { y in numberedImageIndex(pixel: rgbPixel(image: image, x: x, y: y)) }
                    }
                ) == [photoIndex],
                "\(photoIndex)"
            )
        }
    }

    /// 月めくりの写真の枠は、何枚でも 1080 × 1920 の画像の余白 48 の内側に収まり、重ならず、上から順に並び、いちばん下の段まで幅いっぱいに埋まる
    @Test(arguments: 1...12)
    func monthsTilesFillWithoutOverlap(count: Int) throws {
        let frames = monthsShareTileFrames(count: count)
        #expect(frames.count == count)
        for (index, frame) in frames.enumerated() {
            #expect(frame.minX >= 48 - 0.001 && frame.maxX <= 1032 + 0.001 && frame.minY >= 200 - 0.001 && frame.maxY <= 1872 + 0.001)
            #expect(frames[(index + 1)...].allSatisfy { !$0.insetBy(dx: 1, dy: 1).intersects(frame) && $0.minY >= frame.minY })
        }
        let last = try #require(frames.last)
        #expect(abs(last.maxX - 1032) < 0.001 && abs(last.maxY - 1872) < 0.001)
        #expect(abs(frames.filter { $0.minY == last.minY }.map(\.minX).min()! - 48) < 0.001)
    }

    /// 月めくりは 12 枚なら 2 列 6 段、3 枚以下なら 1 列、奇数枚なら最後の 1 枚が 2 列分の幅になる。0 枚以下は枠が無い
    @Test func monthsTilesSwitchColumns() {
        #expect(Set(monthsShareTileFrames(count: 12).map(\.minX)).count == 2)
        #expect(Set(monthsShareTileFrames(count: 12).map(\.minY)).count == 6)
        #expect(monthsShareTileFrames(count: 3).allSatisfy { $0.width == 984 })
        #expect(monthsShareTileFrames(count: 4).allSatisfy { $0.width == 484 })
        #expect(monthsShareTileFrames(count: 5).map(\.width) == [484, 484, 484, 484, 984])
        #expect(monthsShareTileFrames(count: 0).isEmpty)
        #expect(monthsShareTileFrames(count: -1).isEmpty)
    }

    /// でっかい年の数字の輪郭は、どの数字も渡した枠いっぱいの大きさになり、上下が裏返らない (7 は上の辺が左の端まであり、下の左は空く)
    @Test func glyphPathFillsFrame() {
        registerRecapFonts()
        let frame = CGRect(x: 30, y: 40, width: 100, height: 200)
        for digit in 0...9 {
            let bounds = recapGlyphPath(character: Character(String(digit)), font: .unboundedBlack, frame: frame, thickening: 0).cgPath.boundingBoxOfPath
            #expect(abs(bounds.minX - frame.minX) < 0.01 && abs(bounds.minY - frame.minY) < 0.01 && abs(bounds.maxX - frame.maxX) < 0.01 && abs(bounds.maxY - frame.maxY) < 0.01, "\(digit)")
        }
        let seven = recapGlyphPath(character: "7", font: .unboundedBlack, frame: frame, thickening: 0)
        #expect(seven.contains(CGPoint(x: 35, y: 50)))
        #expect(!seven.contains(CGPoint(x: 35, y: 230)))
    }

    /// 輪郭の無い字 (空白) と、書体に無い字 (絵文字) の輪郭は空になる
    @Test(arguments: [" ", "😀"] as [Character])
    func glyphPathIsEmptyWithoutOutline(character: Character) {
        registerRecapFonts()
        #expect(recapGlyphPath(character: character, font: .unboundedBlack, frame: CGRect(x: 30, y: 40, width: 100, height: 200), thickening: 5).isEmpty)
    }

    /// 線を太らせた数字の輪郭は、枠いっぱいの大きさのまま 0 の穴だけが狭くなり、まん中の穴は残る
    @Test func thickenedGlyphKeepsFrameAndNarrowsHole() {
        registerRecapFonts()
        let frame = CGRect(x: 30, y: 40, width: 100, height: 120)
        for digit in 0...9 {
            let bounds = recapGlyphPath(character: Character(String(digit)), font: .unboundedBlack, frame: frame, thickening: 5).cgPath.boundingBoxOfPath
            // 0.5: 曲線を太らせる計算の近似の誤差を許す差
            #expect(abs(bounds.minX - frame.minX) < 0.5 && abs(bounds.minY - frame.minY) < 0.5 && abs(bounds.maxX - frame.maxX) < 0.5 && abs(bounds.maxY - frame.maxY) < 0.5, "\(digit)")
        }
        /// 0 のまん中の高さで、左の端から右の端までの輪郭の外の点の数 (穴の幅)
        func holeWidth(thickening: CGFloat) -> Int {
            (32..<128).filter { x in
                !recapGlyphPath(character: "0", font: .unboundedBlack, frame: frame, thickening: thickening).contains(CGPoint(x: CGFloat(x), y: frame.midY))
            }.count
        }
        #expect(holeWidth(thickening: 5) > 10)
        #expect(holeWidth(thickening: 5) < holeWidth(thickening: 0) - 8)
    }

    /// でっかい年の画像と同じ大きさ・太さで太らせた 6 は、右の切れ目が閉じず、8 に見えない
    @Test func thickenedSixKeepsRightGap() {
        registerRecapFonts()
        let six = recapGlyphPath(character: "6", font: .unboundedBlack, frame: CGRect(x: 0, y: 0, width: 496, height: 586), thickening: 24)
        for x in [300, 330, 360, 390, 420] {
            // 100...290: 上の腕の中から、下の丸の中までの高さ。その間の輪郭の外の点が、切れ目の高さになる
            #expect(six.contains(CGPoint(x: x, y: 100)) && six.contains(CGPoint(x: x, y: 290)), "\(x)")
            // 15: 切れ目が読める高さの見当 (画像の幅 1080 に対して。縦も 24 太らせると 0 から 16 になり、8 に見えた)
            #expect((100...290).filter { !six.contains(CGPoint(x: x, y: $0)) }.count > 15, "\(x)")
        }
    }

    /// 標準の値では、着いた時の札は前のページからの切り替わりの半分を過ぎるまで小さいまま待ち、1 倍をいちばん大きく超えるのは札が濃く見える頃 (切り替わりが終わる前後) になる
    @Test func arrivalBounceIsVisibleAfterTransition() {
        let transitionSeconds = RecapTuning.standard.pageTransitionSeconds
        let motionSeconds = recapMotionFinishedSeconds(tuning: .standard)
        #expect(abs(recapShareArrivalScale(elapsedSeconds: transitionSeconds / 2, motionSeconds: motionSeconds, reducesMotion: false) - 0.7) < 0.000_1)
        let peakSeconds = stride(from: 0.0, to: motionSeconds, by: 0.01).max {
            recapShareArrivalScale(elapsedSeconds: $0, motionSeconds: motionSeconds, reducesMotion: false) < recapShareArrivalScale(elapsedSeconds: $1, motionSeconds: motionSeconds, reducesMotion: false)
        }!
        #expect(peakSeconds > transitionSeconds * 0.9 && peakSeconds < transitionSeconds * 1.3)
    }

    /// 着いた時の札は、1 倍より小さく現れ、途中で 1 倍を超え、動きが終わる秒数からはちょうど 1 倍で止まる
    @Test func arrivalScaleBouncesAndStops() {
        let scales = stride(from: 0.0, to: 1.2, by: 0.02).map { recapShareArrivalScale(elapsedSeconds: $0, motionSeconds: 1.2, reducesMotion: false) }
        #expect(abs(scales[0] - 0.7) < 0.000_1)
        #expect(scales.max()! > 1.03 && scales.max()! < 1.1)
        #expect(scales.min()! >= 0.7 - 0.000_1)
        #expect(abs(scales.last! - 1) < 0.01)
        #expect(recapShareArrivalScale(elapsedSeconds: 1.2, motionSeconds: 1.2, reducesMotion: false) == 1)
        #expect(recapShareArrivalScale(elapsedSeconds: 60, motionSeconds: 1.2, reducesMotion: false) == 1)
    }

    /// 視差効果を減らす設定と、動きの秒数が 0 以下の時は、着いた時も 1 倍のまま動かない
    @Test func arrivalScaleStaysWithoutMotion() {
        for elapsedSeconds in [0, 0.1, 0.4, 2] {
            #expect(recapShareArrivalScale(elapsedSeconds: elapsedSeconds, motionSeconds: 1.2, reducesMotion: true) == 1)
            #expect(recapShareArrivalScale(elapsedSeconds: elapsedSeconds, motionSeconds: 0, reducesMotion: false) == 1)
        }
    }

    /// 横に送る間の札は、まん中ではちょうど 1 倍・傾き無しで、離れるほど縮み、離れた向きへ傾き、1 枚分より先は変わらない
    @Test func swipeAppearanceShrinksAndTiltsAwayFromCenter() {
        #expect(recapShareSwipeAppearance(distance: 0, reducesMotion: false) == (1, 0))
        let half = recapShareSwipeAppearance(distance: 0.5, reducesMotion: false)
        let full = recapShareSwipeAppearance(distance: 1, reducesMotion: false)
        #expect(half.scale < 1 && full.scale < half.scale && full.scale > 0.5)
        #expect(half.rotationDegrees > 0 && full.rotationDegrees > half.rotationDegrees)
        #expect(recapShareSwipeAppearance(distance: -0.5, reducesMotion: false) == (half.scale, -half.rotationDegrees))
        #expect(recapShareSwipeAppearance(distance: 3, reducesMotion: false) == full)
        #expect(recapShareSwipeAppearance(distance: -3, reducesMotion: false) == (full.scale, -full.rotationDegrees))
    }

    /// 視差効果を減らす設定では、横に送る間も札が縮まず、傾かない
    @Test func swipeAppearanceStaysWithReducedMotion() {
        for distance in [-1, -0.5, 0, 0.5, 1] {
            #expect(recapShareSwipeAppearance(distance: distance, reducesMotion: true) == (1, 0))
        }
    }

    /// 形を見せる場所は画面の左右のまん中にある。ページの絵は札をこの場所に置き、入れ物が重ねる一覧は札を画面の幅のまん中に置くため、ずれるとページから一覧に替わる時に札が横に跳ねる
    @Test func previewFrameIsHorizontallyCentered() {
        #expect(abs(ShareSummaryPage.previewFrame.midX - 0.5) < 0.000_1)
    }
}

/// 12 選の枠を選び直す画面に並べる写真 (yearHighlightSlotChoices) と、12 選のページの枠のタップ (yearHighlightSlotIndex) のテスト
struct YearHighlightSlotTests {
    /// month 月の 10 日に撮った、点数 score の写真の評価
    private func evaluation(identifier: String, score: Int, month: Int) -> PhotoEvaluation {
        PhotoEvaluation(
            assetLocalIdentifier: identifier,
            score: score,
            awardTitle: "賞",
            comment: "講評",
            evaluatedAt: .distantPast,
            capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: 10, hour: 12))!
        )
    }

    /// 8 月に 4 枚 (点数の高い順に a・b・c・d)、1 月に 1 枚 (j) の評価済みの写真
    private var monthly: [[PhotoEvaluation]] {
        var monthly = Array(repeating: [PhotoEvaluation](), count: 12)
        monthly[7] = [evaluation(identifier: "a", score: 90, month: 8), evaluation(identifier: "b", score: 80, month: 8), evaluation(identifier: "c", score: 70, month: 8), evaluation(identifier: "d", score: 60, month: 8)]
        monthly[0] = [evaluation(identifier: "j", score: 50, month: 1)]
        return monthly
    }

    /// 先頭は枠の今の写真で、その後に同じ月の評価済みの写真のうち 12 選に入っていない写真が点数の高い順に並ぶ。
    /// 同じ月の 12 選のほかの枠の写真 (c) は並ばない (同じ写真が 2 つの枠に入らないため)
    @Test func currentPhotoComesFirstAndOtherSlotsAreExcluded() {
        let highlights = [evaluation(identifier: "a", score: 90, month: 8), evaluation(identifier: "j", score: 50, month: 1), evaluation(identifier: "c", score: 70, month: 8)]
        #expect(yearHighlightSlotChoices(highlights: highlights, slotIndex: 0, monthlyEvaluations: monthly, calendar: tokyoCalendar).map(\.assetLocalIdentifier) == ["a", "b", "d"])
        #expect(yearHighlightSlotChoices(highlights: highlights, slotIndex: 2, monthlyEvaluations: monthly, calendar: tokyoCalendar).map(\.assetLocalIdentifier) == ["c", "b", "d"])
    }

    /// その月にほかに選べる写真が無い時は、今の写真だけが並ぶ (画面はその旨を出す)
    @Test func onlyCurrentPhotoWhenMonthHasNoOtherChoices() {
        #expect(yearHighlightSlotChoices(highlights: [evaluation(identifier: "j", score: 50, month: 1)], slotIndex: 0, monthlyEvaluations: monthly, calendar: tokyoCalendar).map(\.assetLocalIdentifier) == ["j"])
    }

    /// 枠の写真が monthlyEvaluations に無い時も、今の写真が先頭に並び、その月の評価済みの写真が続く
    @Test func currentPhotoOutsideMonthlyHighlightsStillComesFirst() {
        #expect(yearHighlightSlotChoices(highlights: [evaluation(identifier: "e", score: 55, month: 8)], slotIndex: 0, monthlyEvaluations: monthly, calendar: tokyoCalendar).map(\.assetLocalIdentifier) == ["e", "a", "b", "c", "d"])
    }

    /// 範囲の外の枠と、monthlyEvaluations が 12 か月分無い時
    @Test func outOfRangeSlotAndShortMonthlyHighlights() {
        let highlights = [evaluation(identifier: "a", score: 90, month: 8)]
        #expect(yearHighlightSlotChoices(highlights: highlights, slotIndex: 1, monthlyEvaluations: monthly, calendar: tokyoCalendar).isEmpty)
        #expect(yearHighlightSlotChoices(highlights: highlights, slotIndex: -1, monthlyEvaluations: monthly, calendar: tokyoCalendar).isEmpty)
        #expect(yearHighlightSlotChoices(highlights: highlights, slotIndex: 0, monthlyEvaluations: [], calendar: tokyoCalendar).map(\.assetLocalIdentifier) == ["a"])
    }

    /// 月は渡した暦で数える。東京の 2 月 1 日 3 時 (UTC では 1 月 31 日) に撮った写真の枠は、東京の暦では 2 月の写真から選ぶ
    @Test func usesCalendarForMonth() {
        var monthly = Array(repeating: [PhotoEvaluation](), count: 12)
        monthly[1] = [evaluation(identifier: "f", score: 80, month: 2)]
        monthly[0] = [evaluation(identifier: "j", score: 70, month: 1)]
        #expect(
            yearHighlightSlotChoices(
                highlights: [
                    PhotoEvaluation(
                        assetLocalIdentifier: "early",
                        score: 60,
                        awardTitle: "賞",
                        comment: "講評",
                        evaluatedAt: .distantPast,
                        capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: 2, day: 1, hour: 3))!
                    )
                ],
                slotIndex: 0,
                monthlyEvaluations: monthly,
                calendar: tokyoCalendar
            ).map(\.assetLocalIdentifier) == ["early", "f"]
        )
    }

    /// 選び直した写真を入れた並びは、その枠だけが変わり、保存する形 (写真ライブラリの識別子の並び) のまま
    @Test func choosingReplacesOnlyThatSlot() {
        let highlights = [evaluation(identifier: "a", score: 90, month: 8), evaluation(identifier: "j", score: 50, month: 1)]
        #expect(
            yearHighlightsAfterSwap(
                highlights: highlights,
                index: 0,
                replacementAssetLocalIdentifier: yearHighlightSlotChoices(highlights: highlights, slotIndex: 0, monthlyEvaluations: monthly, calendar: tokyoCalendar)[1].assetLocalIdentifier
            ) == ["b", "j"]
        )
    }

    /// iPhone 17 の画面 (402 × 874) で、12 枚のどの枠のまん中のタップもその枠を返し、枠の間・格子の外・見出しの上のタップは nil を返す
    @Test func slotIndexFollowsDrawnFrames() {
        let size = CGSize(width: 402, height: 874)
        for index in 0..<12 {
            let frame = YearHighlightsPage.photoFrame(index: index, count: 12, size: size)
            #expect(yearHighlightSlotIndex(location: CGPoint(x: frame.midX * size.width, y: frame.midY * size.height), count: 12, size: size) == index)
        }
        let first = YearHighlightsPage.photoFrame(index: 0, count: 12, size: size)
        #expect(yearHighlightSlotIndex(location: CGPoint(x: (first.maxX + YearHighlightsPage.photoFrame(index: 1, count: 12, size: size).minX) / 2 * size.width, y: first.midY * size.height), count: 12, size: size) == nil)
        #expect(yearHighlightSlotIndex(location: CGPoint(x: 200, y: 100), count: 12, size: size) == nil)
        #expect(yearHighlightSlotIndex(location: CGPoint(x: 200, y: 860), count: 12, size: size) == nil)
        #expect(yearHighlightSlotIndex(location: CGPoint(x: first.midX * size.width, y: first.midY * size.height), count: 0, size: size) == nil)
    }

    /// 行った場所を入れるかの切り替えの行は、札の下の形の名前の行と上の端をそろえ、札に重ならず、形の名前の行と同じ左右の端 (札を見せる場所の左右の端) に収まる (iPhone 17 (402×874) と 390×844 の端末)。
    /// 期待する左右の端は、札を見せる場所の左右の余白 (画面の幅の 4%) から書いた値 (402 × 0.04 = 16.08 と 402 × 0.96 = 385.92、390 × 0.04 = 15.6 と 390 × 0.96 = 374.4)。
    /// 共有のボタンに重ならないことは、simtunnel・余った Mac・この Mac の simulator の画面で確かめた (PR #134)
    @Test(arguments: [
        (CGSize(width: 402, height: 874), CGFloat(16.08), CGFloat(385.92)),
        (CGSize(width: 390, height: 844), CGFloat(15.6), CGFloat(374.4)),
    ])
    func placesToggleSitsBesideLayoutName(size: CGSize, expectedMinX: CGFloat, expectedMaxX: CGFloat) {
        let toggle = ShareSummaryPage.toggleRowFrame(screenSize: size)
        #expect(toggle.minY == ShareSummaryPage.layoutNameRowMinY(screenSize: size))
        #expect(toggle.minY >= ShareSummaryPage.previewFrame.maxY * size.height)
        #expect(toggle.height >= 44)
        // 0.001: 割合を掛けた小数の誤差を同じ値と見なす幅
        #expect(abs(toggle.minX - expectedMinX) < 0.001, "\(toggle)")
        #expect(abs(toggle.maxX - expectedMaxX) < 0.001, "\(toggle)")
    }

    /// 切り替えを置く場所 (recapShareToggleRowPlacement) は、切り替えを行の右の端に寄せる。形の名前は同じ行の左に寄せるため、左に寄ると名前に重なる。
    /// 幅 60 の赤い四角を切り替えの代わりに置いて描き、行の右の端の内側が赤く、四角の左の外側と行の左の端と行の右の端の外側が赤くないことを見る
    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 390, height: 844)])
    func placesTogglePlacementAlignsToTrailingEdge(size: CGSize) {
        // 60: 切り替え (印と添え書き) より細く、行の左の端と見分けられる幅
        let stubWidth: CGFloat = 60
        let row = ShareSummaryPage.toggleRowFrame(screenSize: size)
        let image = renderedTestImage(
            content: ZStack(alignment: .topLeading) {
                Color.white
                // 純色の赤 (Color.red は端末の赤 (255, 59, 48) で、緑と青が 0 でないため使わない)
                Color(red: 1, green: 0, blue: 0).frame(width: stubWidth, height: row.height).recapShareToggleRowPlacement(screenSize: size)
            }
            .frame(width: size.width, height: size.height)
        )
        let isRed = { (x: CGFloat) in
            // 250・5: 色の空間の変換で数段ずれても赤と見なす幅
            guard let pixel = rgbPixel(image: image, x: Int(x), y: Int(row.midY)) else { return false }
            return pixel.red >= 250 && pixel.green <= 5 && pixel.blue <= 5
        }
        // 3: 四角の縁の画素の滲みを避ける内側・外側の距離
        #expect(isRed(row.maxX - 3))
        #expect(isRed(row.maxX - stubWidth + 3))
        #expect(!isRed(row.maxX - stubWidth - 3))
        #expect(!isRed(row.minX + 3))
        #expect(!isRed(row.maxX + 3))
    }

    /// どの形の名前 (英語と日本語) も、切り替えと並べて名前の行の幅に収まる (狭い方の 390×844 の端末)。
    /// 名前は行の左、切り替えは行の右に寄せるため (placesTogglePlacementAlignsToTrailingEdge)、2 つの幅の和が行の幅以下なら重ならない
    @Test(arguments: ["en", "ja"])
    func placesToggleDoesNotOverlapLayoutName(language: String) {
        registerRecapFonts()
        let locale = Locale(identifier: language)
        let row = ShareSummaryPage.toggleRowFrame(screenSize: CGSize(width: 390, height: 844))
        // 1000: 切り替えと名前の 1 行が縮まずに入る大きさ
        let fittingSize = CGSize(width: 1000, height: 1000)
        let toggleWidth = UIHostingController(rootView: RecapSharePlacesToggle(isOn: true, foregroundColor: .ink).environment(\.locale, locale))
            .sizeThatFits(in: fittingSize).width
        // 51: UISwitch の幅。これより狭い時は切り替えを測れていない
        #expect(toggleWidth > 51, "\(toggleWidth)")
        for layout in RecapShareLayout.allCases {
            var name = layout.name
            name.locale = locale
            let nameWidth = UIHostingController(rootView: RecapShareLayoutName(name: name).fixedSize().environment(\.locale, locale))
                .sizeThatFits(in: fittingSize).width
            #expect(nameWidth > 0, "\(layout)")
            #expect(nameWidth + toggleWidth <= row.width, "\(layout): \(nameWidth) + \(toggleWidth) > \(row.width)")
        }
    }

    /// 切り替えの添え書きは端末の言語で訳される (英語の Add places と日本語の場所も入れるで幅が変わる)。
    /// placesToggleDoesNotOverlapLayoutName が日本語の添え書きの幅を測れていることの確かめ
    @Test func placesToggleLabelFollowsLocale() {
        registerRecapFonts()
        let widths = ["en", "ja"].map { language in
            UIHostingController(rootView: RecapSharePlacesToggle(isOn: true, foregroundColor: .ink).environment(\.locale, Locale(identifier: language)))
                // 1000: 切り替えが縮まずに入る大きさ
                .sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
        }
        #expect(widths[0] != widths[1], "\(widths)")
    }

    /// 形の名前は端末の言語で訳される (英語の Grid と日本語のグリッドで幅が変わる)。
    /// placesToggleDoesNotOverlapLayoutName が日本語の形の名前の幅を測れていることの確かめ
    @Test func layoutNameFollowsLocale() {
        registerRecapFonts()
        let widths = ["en", "ja"].map { language in
            var name = RecapShareLayout.grid.name
            name.locale = Locale(identifier: language)
            return UIHostingController(rootView: RecapShareLayoutName(name: name).fixedSize().environment(\.locale, Locale(identifier: language)))
                // 1000: 名前の 1 行が縮まずに入る大きさ
                .sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
        }
        #expect(widths[0] != widths[1], "\(widths)")
    }

    /// numbers の形は、入れない側 (既定) では行った場所の数の札を置かず、12 選の枚数の札を下の段の幅いっぱいに広げる。入れる側では下の段に行った場所の数と 12 選の枚数の札を並べる
    @Test func numbersTilesLeaveOutPlaceCountUnlessIncluded() {
        let excluded = recapShareNumbersTileFrames(includesPlaces: false)
        #expect(excluded.map(\.tile) == [.photoCount, .topMonth, .highlightCount])
        #expect(excluded.last?.frame == CGRect(x: 48, y: 1146, width: 984, height: 208))
        let included = recapShareNumbersTileFrames(includesPlaces: true)
        #expect(included.map(\.tile) == [.photoCount, .topMonth, .placeCount, .highlightCount])
        #expect(included.first { $0.tile == .placeCount }?.frame == CGRect(x: 48, y: 1146, width: 484, height: 208))
    }

    /// 書き出した numbers の形の画像で、行った場所の数の札 (黄) の場所は、入れる側では黄、入れない側では 12 選の枚数の札 (青緑) になる
    @Test func numbersImageShowsPlaceCountOnlyWhenIncluded() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 540
        // (230, 665): 横 1080 の画像の (460, 1330) を 540 の画像に半分にした位置。行った場所の数の札 (x 48〜532・y 1146〜1354) の中で、札の名前と値の文字が無く、角の丸み (28) にかからない右下のあたり
        let pixel = { (includesPlaces: Bool) in
            rgbPixel(image: renderRecapShareImage(layout: .numbers, page: sharePage(highlightCount: 12), includesPlaces: includesPlaces, tuning: tuning), x: 230, y: 665)
        }
        // 0xFFD23E: RecapColor.yellow。0x19C2C2: RecapColor.teal。3: 色の空間の変換で数段ずれても同じ色と見なす幅
        let isColor = { (pixel: (red: UInt8, green: UInt8, blue: UInt8)?, hex: Int) in
            guard let pixel else { return false }
            return abs(Int(pixel.red) - (hex >> 16 & 0xFF)) <= 3 && abs(Int(pixel.green) - (hex >> 8 & 0xFF)) <= 3 && abs(Int(pixel.blue) - (hex & 0xFF)) <= 3
        }
        #expect(isColor(pixel(true), 0xFFD23E))
        #expect(isColor(pixel(false), 0x19C2C2))
    }

    /// numbers の形の「場所」の札は、地名を付けた場所が無い時に 0 ではなく "-" を書き、1 か所以上ならその数を書く
    @Test func placeCountTextUsesDashWithoutPlaces() {
        #expect(recapSharePlaceCountText(placeCount: 0) == "-")
        #expect(recapSharePlaceCountText(placeCount: 1) == 1.formatted())
        #expect(recapSharePlaceCountText(placeCount: 1_234) == 1_234.formatted())
    }
}
