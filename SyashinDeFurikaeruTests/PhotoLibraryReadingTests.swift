import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import SyashinDeFurikaeru

/// 写真の画像を PCC に渡す大きさに縮める処理 (downsampledImage(imageData:longEdgePixels:)) と、今年の写真の識別子を取る処理のテスト
struct PhotoLibraryReadingTests {
    /// width × height の PNG のデータ
    private func pngData(width: Int, height: Int) throws -> Data {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination,
            try #require(
                CGContext(
                    data: nil,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )?
                .makeImage()
            ),
            nil
        )
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func shrinksLandscapeImageToLongEdge() throws {
        let image = try #require(downsampledImage(imageData: try pngData(width: 2000, height: 1000), longEdgePixels: 1024))
        #expect((image.width, image.height) == (1024, 512))
    }

    @Test func shrinksPortraitImageToLongEdge() throws {
        let image = try #require(downsampledImage(imageData: try pngData(width: 1000, height: 2000), longEdgePixels: 1024))
        #expect((image.width, image.height) == (512, 1024))
    }

    @Test func doesNotEnlargeSmallImage() throws {
        let image = try #require(downsampledImage(imageData: try pngData(width: 400, height: 300), longEdgePixels: 1024))
        #expect((image.width, image.height) == (400, 300))
    }

    @Test func returnsNilForNonPositiveLongEdgeAndUnreadableData() throws {
        #expect(downsampledImage(imageData: try pngData(width: 400, height: 300), longEdgePixels: 0) == nil)
        #expect(downsampledImage(imageData: Data("not an image".utf8), longEdgePixels: 1024) == nil)
    }

    @Test func returnsNoIdentifiersForNonPositiveLimit() {
        #expect(thisYearPhotoIdentifiers(now: Date(), calendar: Calendar(identifier: .gregorian), limit: 0).isEmpty)
    }

    @Test func sampleImageHasRequestedLongEdge() throws {
        let image = try sampleImage(sampleIdentifier: "sample-1", longEdgePixels: 1024)
        #expect((image.width, image.height) == (1024, 768))
    }
}
