import CoreGraphics
import Foundation
import ImageIO
import Photos
import Synchronization
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import SyashinDeFurikaeru

/// 写真の画像を PCC に渡す大きさに縮める処理 (downsampledImage(imageData:longEdgePixels:)・decodedPhotoImage(imageData:longEdgePixels:))、
/// 写真のデータと縮めた画像の取得の結果を分ける処理 (photoImageDataResult(imageData:info:)・photoThumbnailResult(image:info:)) と、振り返る年の写真の識別子を取る処理のテスト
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

    /// width × height の画像を、横に倒れた向き (right) として持つ UIImage
    private func sidewaysImage(width: Int, height: Int) throws -> UIImage {
        UIImage(cgImage: try #require(UIImage(data: try pngData(width: width, height: height))?.cgImage), scale: 1, orientation: .right)
    }

    /// 写真のデータが渡された時は、そのデータを返す
    @Test func photoImageDataResultReturnsDataWhenProvided() throws {
        let data = Data([1, 2, 3])
        #expect(try photoImageDataResult(imageData: data, info: nil).get() == data)
    }

    /// 写真のデータが無い時は、info の PHImageErrorKey のエラーの domain と code を入れた dataUnavailable を返す
    @Test func photoImageDataResultReportsErrorDomainAndCodeWhenDataIsMissing() {
        #expect(throws: PhotoImageLoadingError.dataUnavailable(errorDomain: "CloudPhotoLibraryErrorDomain", errorCode: 81)) {
            try photoImageDataResult(
                imageData: nil,
                info: [PHImageErrorKey: NSError(domain: "CloudPhotoLibraryErrorDomain", code: 81)]
            )
            .get()
        }
    }

    /// 写真のデータも PHImageErrorKey のエラーも無い時は、domain と code が nil の dataUnavailable を返す
    @Test func photoImageDataResultReportsNilDomainAndCodeWithoutError() {
        #expect(throws: PhotoImageLoadingError.dataUnavailable(errorDomain: nil, errorCode: nil)) {
            try photoImageDataResult(imageData: nil, info: nil).get()
        }
        #expect(throws: PhotoImageLoadingError.dataUnavailable(errorDomain: nil, errorCode: nil)) {
            try photoImageDataResult(imageData: nil, info: [PHImageCancelledKey: true]).get()
        }
    }

    /// 縮めた画像が無い時は、写真のデータが無い時と同じく、info のエラーの domain と code を入れた dataUnavailable を返す
    @Test func photoThumbnailResultReportsErrorDomainAndCodeWhenImageIsMissing() {
        #expect(throws: PhotoImageLoadingError.dataUnavailable(errorDomain: "CloudPhotoLibraryErrorDomain", errorCode: 81)) {
            try photoThumbnailResult(image: nil, info: [PHImageErrorKey: NSError(domain: "CloudPhotoLibraryErrorDomain", code: 81)]).get()
        }
        #expect(throws: PhotoImageLoadingError.dataUnavailable(errorDomain: nil, errorCode: nil)) {
            try photoThumbnailResult(image: nil, info: nil).get()
        }
    }

    /// 縮めた画像が上向きの時は、中の画像の縦横をそのまま返す
    @Test func photoThumbnailResultKeepsUprightImage() throws {
        let image = try photoThumbnailResult(image: UIImage(data: try pngData(width: 4, height: 2)), info: nil).get()
        #expect((image.width, image.height) == (4, 2))
    }

    /// 縮めた画像が横に倒れた向き (right) の時は、向きを反映して縦横を入れ替えた画像を返す
    @Test func uprightImageRotatesSidewaysImage() throws {
        let image = try #require(uprightImage(image: try sidewaysImage(width: 4, height: 2)))
        #expect((image.width, image.height) == (2, 4))
    }

    /// 画像として読めるデータは、長い辺を longEdgePixels に縮めた画像にする
    @Test func decodedPhotoImageShrinksReadableData() throws {
        let image = try decodedPhotoImage(imageData: try pngData(width: 2000, height: 1000), longEdgePixels: 1024)
        #expect((image.width, image.height) == (1024, 512))
    }

    /// 画像として読めないデータは、undecodable を投げる
    @Test func decodedPhotoImageThrowsUndecodableForUnreadableData() {
        #expect(throws: PhotoImageLoadingError.undecodable) {
            try decodedPhotoImage(imageData: Data("not an image".utf8), longEdgePixels: 1024)
        }
    }

    @Test func returnsNoIdentifiersForNonPositiveLimit() {
        #expect(recapYearPhotoIdentifiers(year: 2026, calendar: Calendar(identifier: .gregorian), limit: 0).isEmpty)
    }

    @Test func sampleImageHasRequestedLongEdge() throws {
        let image = try sampleImage(sampleIdentifier: "sample-1", longEdgePixels: 1024)
        #expect((image.width, image.height) == (1024, 768))
    }

    @Test func cancellableCallbackResultReturnsCallbackValue() async throws {
        #expect(
            try await cancellableCallbackResult { finish in
                finish(.success(42))
                return {}
            } == 42
        )
    }

    @Test func cancellableCallbackResultThrowsCallbackError() async {
        /// callback が返すエラー
        struct CallbackError: Error, Equatable {}
        await #expect(throws: CallbackError()) {
            try await cancellableCallbackResult { (finish: @escaping @Sendable (Result<Int, any Error>) -> Void) in
                finish(.failure(CallbackError()))
                return {}
            }
        }
    }

    @Test func cancellableCallbackResultStopsWithoutWaitingForCallbackAndCancelsOperation() async {
        let cancelCount = CallCounter()
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let clock = ContinuousClock()
        let start = clock.now
        let task = Task {
            try await cancellableCallbackResult { (_: @escaping @Sendable (Result<Int, any Error>) -> Void) in
                // callback を呼ばない (iCloud から写真が届かない場合を作る)
                startedContinuation.yield()
                return { cancelCount.increment() }
            }
        }
        // 処理が始まった合図を 1 回待ってからやめる
        for await _ in started {
            break
        }
        task.cancel()
        // やめる合図に応じずに待ち続ける時に、テストを止めずに落とすため 5 秒で打ち切る (打ち切ると PhotoEvaluationTimeoutError になる)
        await #expect(throws: CancellationError.self) {
            try await firstResult(timeoutSeconds: 5) { try await task.value }
        }
        #expect(cancelCount.count == 1)
        // callback を待てば終わらない。2 秒はテストの実行環境の遅れの見込み
        #expect(start.duration(to: clock.now) < .seconds(2))
    }

    @Test func cancellableCallbackResultCancelsOperationWhenCancelledBeforeStart() async {
        let cancelCount = CallCounter()
        let task = Task {
            // 始める前にやめる合図が届くように、やめる合図を待つ
            while !Task.isCancelled {
                await Task.yield()
            }
            return try await cancellableCallbackResult { (_: @escaping @Sendable (Result<Int, any Error>) -> Void) in
                { cancelCount.increment() }
            }
        }
        task.cancel()
        // やめる合図に応じずに待ち続ける時に、テストを止めずに落とすため 5 秒で打ち切る (打ち切ると PhotoEvaluationTimeoutError になる)
        await #expect(throws: CancellationError.self) {
            try await firstResult(timeoutSeconds: 5) { try await task.value }
        }
        #expect(cancelCount.count == 1)
    }
}

/// 呼ばれた回数を数える。別のスレッドから呼ばれるため、Mutex で守る
nonisolated final class CallCounter: Sendable {
    /// 呼ばれた回数
    private let value = Mutex(0)

    /// 呼ばれた回数
    var count: Int { value.withLock { $0 } }

    /// 呼ばれた回数を 1 足す
    func increment() {
        value.withLock { $0 += 1 }
    }
}
