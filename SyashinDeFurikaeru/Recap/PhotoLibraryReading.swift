import CoreGraphics
import Foundation
import ImageIO
import Photos
import Synchronization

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
    return try decodedPhotoImage(
        imageData: try await cancellableCallbackResult { finish in
            let requestID = PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { imageData, _, _, info in
                finish(photoImageDataResult(imageData: imageData, info: info))
            }
            return { PHImageManager.default().cancelImageRequest(requestID) }
        },
        longEdgePixels: longEdgePixels
    )
}

/// 写真ライブラリが写真のデータの取得の callback に渡した imageData と info を、取れたデータか、取れなかった理由 (PhotoImageLoadingError.dataUnavailable) にする。
/// 理由には info の PHImageErrorKey のエラーの domain と code (無い時は nil) だけを入れる
nonisolated func photoImageDataResult(imageData: Data?, info: [AnyHashable: Any]?) -> Result<Data, any Error> {
    if let imageData {
        return .success(imageData)
    }
    let error = info?[PHImageErrorKey] as? NSError
    return .failure(PhotoImageLoadingError.dataUnavailable(errorDomain: error?.domain, errorCode: error?.code))
}

/// imageData を downsampledImage(imageData:longEdgePixels:) で縮めた画像にして返す。画像として読めない時は PhotoImageLoadingError.undecodable を投げる
nonisolated func decodedPhotoImage(imageData: Data, longEdgePixels: Int) throws -> CGImage {
    guard let image = downsampledImage(imageData: imageData, longEdgePixels: longEdgePixels) else {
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

/// start で始めた、完了を callback で知らせる処理の結果を返す。start は結果を渡す関数 (finish) を受け取って処理を始め、処理をやめる関数を返す。
/// 呼び出した側がやめた時は、処理の結果を待たずに CancellationError を投げ、start が返したやめる関数を呼ぶ
/// (写真ライブラリの画像の取得のように、callback が来るまでやめる合図に応じない処理を、やめる合図ですぐ終えるため)
nonisolated func cancellableCallbackResult<Value: Sendable>(
    start: (@escaping @Sendable (Result<Value, any Error>) -> Void) -> @Sendable () -> Void
) async throws -> Value {
    let gate = FirstResultGate<Value>()
    let cancelOperation = CancelOperationBox()
    return try await withTaskCancellationHandler {
        cancelOperation.set(operation: start { gate.finish(result: $0) })
        return try await withCheckedThrowingContinuation { continuation in
            gate.wait(continuation: continuation)
        }
    } onCancel: {
        gate.finish(result: .failure(CancellationError()))
        cancelOperation.run()
    }
}

/// cancellableCallbackResult(start:) が、始めた処理をやめる関数を、やめる合図が届いた時に呼べるように持つ
nonisolated final class CancelOperationBox: Sendable {
    /// 始めた処理をやめる関数と、やめる合図が先に届いたか。やめる合図とやめる関数の登録が別のスレッドから来るため、Mutex で守る
    private let state = Mutex<(operation: (@Sendable () -> Void)?, isCancelled: Bool)>((nil, false))

    /// やめる関数を持つ。やめる合図が先に届いていた時は、すぐ呼ぶ
    func set(operation: @escaping @Sendable () -> Void) {
        if state.withLock({ state in
            state.operation = operation
            return state.isCancelled
        }) {
            operation()
        }
    }

    /// 持っているやめる関数を呼ぶ。まだ持っていない時は、持った時に呼ぶ
    func run() {
        state.withLock { state in
            state.isCancelled = true
            return state.operation
        }?()
    }
}
