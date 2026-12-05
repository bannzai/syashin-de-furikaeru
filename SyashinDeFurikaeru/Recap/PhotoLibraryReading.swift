import CoreGraphics
import Foundation
import ImageIO
import Photos

/// 写真ライブラリから写真の画像を読めなかった理由。写真ライブラリの識別子を持たない (PCC の実測の記録に書き出すため)
nonisolated enum PhotoImageLoadingError: Error, Equatable, Sendable {
    /// 識別子の写真が写真ライブラリに無い (消された等)
    case assetNotFound
    /// 写真のデータを取れなかった (iCloud から取れなかった等)。写真ライブラリが返したエラーの domain と code (無い時は nil)
    case dataUnavailable(errorDomain: String?, errorCode: Int?)
    /// 取れたデータを画像として読めなかった
    case undecodable
}

/// calendar で数えて now と同じ年に撮った写真 (画像だけ。動画を含めない) の写真ライブラリの識別子を、撮影日時の新しい順に limit 枚まで返す。
/// limit が 0 以下の時は空を返す。写真へのアクセスの許可が無い時は写真ライブラリが空を返す
nonisolated func thisYearPhotoIdentifiers(now: Date, calendar: Calendar, limit: Int) -> [String] {
    guard limit > 0, let year = calendar.dateInterval(of: .year, for: now) else {
        return []
    }
    let options = PHFetchOptions()
    options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@", year.start as NSDate, year.end as NSDate)
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.fetchLimit = limit
    let assets = PHAsset.fetchAssets(with: .image, options: options)
    return (0..<assets.count).map { assets.object(at: $0).localIdentifier }
}

/// 写真ライブラリの識別子 (localIdentifier) の写真を、長辺が longEdgePixels 以下になるように縮めた画像にして返す。
/// iCloud にだけある写真は iCloud から取る。読めない時は PhotoImageLoadingError を投げる
nonisolated func loadPhotoImage(localIdentifier: String, longEdgePixels: Int) async throws -> CGImage {
    guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject else {
        throw PhotoImageLoadingError.assetNotFound
    }
    let options = PHImageRequestOptions()
    options.isNetworkAccessAllowed = true
    options.deliveryMode = .highQualityFormat
    guard
        let image = downsampledImage(
            imageData: try await withCheckedThrowingContinuation { continuation in
                PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { imageData, _, _, info in
                    if let imageData {
                        continuation.resume(returning: imageData)
                    } else {
                        let error = info?[PHImageErrorKey] as? NSError
                        continuation.resume(throwing: PhotoImageLoadingError.dataUnavailable(errorDomain: error?.domain, errorCode: error?.code))
                    }
                }
            },
            longEdgePixels: longEdgePixels
        )
    else {
        throw PhotoImageLoadingError.undecodable
    }
    return image
}

/// 画像のデータ (imageData) を、長辺が longEdgePixels 以下になるように縮め、撮影時の向き (EXIF の Orientation) を反映した画像にして返す。
/// 元の画像の長辺が longEdgePixels より短い時は拡大しない。読めないデータと、longEdgePixels が 0 以下の時は nil を返す
nonisolated func downsampledImage(imageData: Data, longEdgePixels: Int) -> CGImage? {
    guard longEdgePixels > 0, let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
        return nil
    }
    return CGImageSourceCreateThumbnailAtIndex(
        source,
        0,
        [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdgePixels,
        ] as CFDictionary
    )
}
