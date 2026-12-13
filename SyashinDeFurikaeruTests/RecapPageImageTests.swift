import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// width × height ピクセルに書き出す調整する値
private func exportTuning(width: Int, height: Int) -> RecapTuning {
    var tuning = RecapTuning.standard
    tuning.exportPixelWidth = width
    tuning.exportPixelHeight = height
    return tuning
}

/// 動きが終わった秒数 (recapMotionFinishedSeconds) より前は黒、その秒数からは白い四角を画面いっぱいに描くページ。背景は橙
private nonisolated struct MotionFinishedStubPage: RecapPage {
    /// 橙
    var backgroundColor: RecapColor { .orange }
    /// 黒
    var foregroundColor: RecapColor { .ink }
    /// 名前は使わない
    var pageName: LocalizedStringResource { "Stub" }

    /// elapsedSeconds が動きの終わった秒数に届いているかで色を変えた、画面いっぱいの四角
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: "stub",
                kind: .roundedRectangle(cornerRadius: 0),
                frame: CGRect(x: 0, y: 0, width: 1, height: 1),
                color: elapsedSeconds >= recapMotionFinishedSeconds(tuning: tuning) ? RecapColor(red: 1, green: 1, blue: 1) : RecapColor(red: 0, green: 0, blue: 0)
            )
        ]
    }

    /// ページだけの要素は描かない
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView { AnyView(EmptyView()) }
}

/// 画面の上半分にだけ白い四角を描くページ。背景は橙。書き出した画像の上下が逆になっていないかを見るためのもの
private nonisolated struct TopHalfStubPage: RecapPage {
    /// 橙
    var backgroundColor: RecapColor { .orange }
    /// 黒
    var foregroundColor: RecapColor { .ink }
    /// 名前は使わない
    var pageName: LocalizedStringResource { "Stub" }

    /// 画面の上半分を覆う白い四角
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [RecapHeroElement(id: "stub", kind: .roundedRectangle(cornerRadius: 0), frame: CGRect(x: 0, y: 0, width: 1, height: 0.5), color: RecapColor(red: 1, green: 1, blue: 1))]
    }

    /// ページだけの要素は描かない
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView { AnyView(EmptyView()) }
}

/// 振り返りのページを画像に書き出す処理 (renderRecapPageImage・writeRecapPageImage) のテスト
@MainActor
struct RecapPageImageTests {
    @Test func rendersImageOfStandardExportSize() throws {
        let image = try #require(renderRecapPageImage(page: PhotoCountPage(year: 2026, photoCount: 1234), tuning: .standard))
        #expect(image.width == 1080)
        #expect(image.height == 1920)
    }

    /// 書き出す画像の大きさ (調整する値) を変えると、画像の大きさが変わる
    @Test func exportSizeChangesImageSize() throws {
        let image = try #require(renderRecapPageImage(page: MonthlyPhotoCountPage(year: 2026, monthlyCounts: sampleRecapMonthlyPhotoCounts), tuning: exportTuning(width: 720, height: 1280)))
        #expect(image.width == 720)
        #expect(image.height == 1280)
    }

    /// 0 以下の大きさは 1 ピクセルにして描く
    @Test func nonPositiveExportSizeRendersOnePixel() throws {
        let image = try #require(renderRecapPageImage(page: PhotoCountPage(year: 2026, photoCount: 1), tuning: exportTuning(width: 0, height: -5)))
        #expect(image.width == 1)
        #expect(image.height == 1)
    }

    /// 画像の真ん中より上の左端 (見出しの左の余白) はページ 1 の背景色 (黄緑) で描かれる
    @Test func rendersPageBackgroundColor() throws {
        let pixel = try #require(rgbPixel(image: renderRecapPageImage(page: PhotoCountPage(year: 2026, photoCount: 1234), tuning: exportTuning(width: 100, height: 200)), x: 1, y: 60))
        #expect(abs(Double(pixel.red) / 255 - RecapColor.lime.red) < 0.05)
        #expect(abs(Double(pixel.green) / 255 - RecapColor.lime.green) < 0.05)
        #expect(abs(Double(pixel.blue) / 255 - RecapColor.lime.blue) < 0.05)
    }

    /// 書き出す画像は、動きが全部終わった時の絵になる
    @Test func rendersMotionFinishedFrame() throws {
        let pixel = try #require(rgbPixel(image: renderRecapPageImage(page: MotionFinishedStubPage(), tuning: exportTuning(width: 100, height: 200)), x: 50, y: 100))
        // 250: 白 (255) の色の変換の誤差を許し、黒 (0) や橙の青 (約 31) と見分けられる境
        #expect(pixel.red > 250)
        #expect(pixel.green > 250)
        #expect(pixel.blue > 250)
    }

    /// 画面の上に置いた要素は画像の上に描かれ、上下が逆にならない
    @Test func rendersTopOfPageAtTopOfImage() throws {
        let image = renderRecapPageImage(page: TopHalfStubPage(), tuning: exportTuning(width: 100, height: 200))
        // 250: 白 (255) の色の変換の誤差を許し、橙の緑 (0x6A = 106) と見分けられる境
        #expect(try #require(rgbPixel(image: image, x: 50, y: 25)).green > 250)
        #expect(abs(Double(try #require(rgbPixel(image: image, x: 50, y: 175)).green) / 255 - RecapColor.orange.green) < 0.05)
    }

    /// 枚数の数字 (文字) が黄緑の地の上に描かれる
    @Test func rendersNumberText() throws {
        let image = renderRecapPageImage(page: PhotoCountPage(year: 2026, photoCount: 8), tuning: exportTuning(width: 100, height: 200))
        // y = 94: 100 × 200 の画像で、数字の枠 (高さの 40% から 12.4%) の中の行。x = 10..<90: 数字の枠の左右の範囲
        let row = (10..<90).compactMap { x in rgbPixel(image: image, x: x, y: 94) }
        #expect(row.count == 80)
        // 60: 黒い数字 (0x0B = 11) と黄緑の地 (赤が 0xC6 = 198) を、赤の値で見分けられる境
        #expect(row.contains { $0.red < 60 })
    }

    /// PNG のファイルに書き、読み直すと同じ大きさの画像になる。同じ名前で書き直すと上書きする
    @Test func writesPNGFileOverwritingSameName() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "RecapPageImageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let page = PhotoCountPage(year: 2026, photoCount: 1234)
        _ = try writeRecapPageImage(page: page, tuning: exportTuning(width: 30, height: 40), directory: directory, fileName: "page.png")
        let source = try #require(CGImageSourceCreateWithURL(try writeRecapPageImage(page: page, tuning: exportTuning(width: 60, height: 80), directory: directory, fileName: "page.png") as CFURL, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.png")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 60)
        #expect(image.height == 80)
    }

    /// 起動した時に、共有シートに渡したまとめの画像と振り返りの動画だけを消し、ほかのファイルは残す
    @Test func removeLeftoverSharedRecapFilesRemovesOnlySharedFiles() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in ["\(sharedRecapFilePrefix)page-grid.png", "\(sharedRecapFilePrefix)video.mp4", "other.png", "other.mp4", "\(sharedRecapFilePrefix)4.txt"] {
            try Data().write(to: directory.appending(path: name))
        }
        removeLeftoverSharedRecapFiles(directory: directory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).sorted() == ["other.mp4", "other.png", "\(sharedRecapFilePrefix)4.txt"])
    }
}

/// image の (x, y) (左上が原点) の画素の赤・緑・青 (0〜255)。image が nil の時と画素を読めない時は nil
func rgbPixel(image: CGImage?, x: Int, y: Int) -> (red: UInt8, green: UInt8, blue: UInt8)? {
    guard let image else { return nil }
    var bytes = [UInt8](repeating: 0, count: 4)
    return bytes.withUnsafeMutableBytes { buffer in
        guard
            let context = CGContext(
                data: buffer.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return false }
        // CGContext は左下が原点のため、取り出す画素が (0, 0) に来るように画像をずらして描く
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return true
    } ? (bytes[0], bytes[1], bytes[2]) : nil
}
