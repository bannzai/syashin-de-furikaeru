import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import SyashinDeFurikaeru

/// width × height ピクセルに書き出す調整する値
private func exportTuning(width: Int, height: Int) -> RecapTuning {
    var tuning = RecapTuning.standard
    tuning.exportPixelWidth = width
    tuning.exportPixelHeight = height
    return tuning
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

    /// 画像の真ん中より上の左端 (見出しの左の余白) はページ 1 の背景色 (朱色) で描かれる
    @Test func rendersPageBackgroundColor() throws {
        let pixel = try #require(rgbPixel(image: renderRecapPageImage(page: PhotoCountPage(year: 2026, photoCount: 1234), tuning: exportTuning(width: 100, height: 200)), x: 1, y: 60))
        #expect(abs(Double(pixel.red) / 255 - recapVermilion.red) < 0.05)
        #expect(abs(Double(pixel.green) / 255 - recapVermilion.green) < 0.05)
        #expect(abs(Double(pixel.blue) / 255 - recapVermilion.blue) < 0.05)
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
}

/// image の (x, y) (左上が原点) の画素の赤・緑・青 (0〜255)。image が nil の時と画素を読めない時は nil
private func rgbPixel(image: CGImage?, x: Int, y: Int) -> (red: UInt8, green: UInt8, blue: UInt8)? {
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
