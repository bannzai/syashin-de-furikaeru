import Foundation
import Photos
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// 写真ライブラリから画像を読む 2 つの読み方 (元のデータを読んで縮める loadPhotoImage と、大きさを渡して写真ライブラリに縮めさせる requestImage) の秒数を比べる。
/// 4032 × 3024 の画像を simulator の写真ライブラリに足して、長辺 1024 と 256 で 5 回ずつ読み、秒数を出力する (CI のログで読む)
@Suite(.serialized)
struct PhotoReadingProbeTests {
    @Test func comparesReadingMethods() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        var localIdentifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetChangeRequest.creationRequestForAsset(
                from: UIGraphicsImageRenderer(
                    size: CGSize(width: 4032, height: 3024),
                    format: {
                        let format = UIGraphicsImageRendererFormat()
                        format.scale = 1
                        return format
                    }()
                ).image { context in
                    for index in 0..<200 {
                        UIColor(hue: CGFloat(index % 37) / 37, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                        context.fill(CGRect(x: (index * 211) % 4032, y: (index * 157) % 3024, width: 400, height: 300))
                    }
                }
            )
            request.creationDate = Date(timeIntervalSince1970: 915_148_800)
            localIdentifier = request.placeholderForCreatedAsset?.localIdentifier
        }
        let identifier = try #require(localIdentifier)
        let clock = ContinuousClock()
        for longEdgePixels in [1024, 256] {
            for round in 0..<5 {
                var start = clock.now
                let dataImage = try await loadPhotoImage(localIdentifier: identifier, longEdgePixels: longEdgePixels)
                let dataSeconds = (clock.now - start) / .seconds(1)
                start = clock.now
                let sizeImage = try await requestImageProbe(localIdentifier: identifier, longEdgePixels: longEdgePixels)
                print(
                    "READ_PROBE long=\(longEdgePixels) round=\(round) data=\(dataSeconds) (\(dataImage.width)x\(dataImage.height)) requestImage=\((clock.now - start) / .seconds(1)) (\(sizeImage.width)x\(sizeImage.height))"
                )
            }
        }
    }

    /// requestImage に長辺 longEdgePixels の大きさを渡して読み、UIImage を CGImage にして返す
    private func requestImageProbe(localIdentifier: String, longEdgePixels: Int) async throws -> CGImage {
        let asset = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject)
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        let image: UIImage = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: longEdgePixels, height: longEdgePixels),
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: PhotoImageLoadingError.undecodable)
                }
            }
        }
        return try #require(image.cgImage)
    }
}
