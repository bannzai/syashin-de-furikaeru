import Foundation
import Photos
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// simulator の写真ライブラリに、撮影日時 creationDate・お気に入りの印 isFavorite の 1 ピクセルの画像を足す
private nonisolated func addPhoto(creationDate: Date, isFavorite: Bool) async throws {
    try await PHPhotoLibrary.shared().performChanges {
        let request = PHAssetChangeRequest.creationRequestForAsset(
            from: UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            }
        )
        request.creationDate = creationDate
        request.isFavorite = isFavorite
    }
}

/// PhotoKit から読み出す処理 (PhotoKitLibrary) のテスト。
/// CI (.github/workflows/ci-test.yml) が、テストの前に simulator で写真へのアクセスを許可してから実行する。
/// simulator の写真ライブラリに画像を足すため、実行するたびに画像が増える。撮影日時で見分けるため、増えても結果は変わらない
@Suite(.serialized)
struct PhotoKitLibraryTests {
    /// 写真へのアクセスを許可した simulator で、許可の状態を authorized と返す
    @Test func returnsAuthorizedWhenGranted() {
        #expect(PhotoKitLibrary().access() == .authorized)
    }

    /// 求めた年に撮った写真の撮影日時とお気に入りの印を読み、ほかの年の写真を含めない
    @Test func readsPhotosOfRequestedYear() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        // 写真ライブラリに元から入っている写真と重ならない、秒まで決めた撮影日時
        let favoriteDate = tokyoCalendar.date(from: DateComponents(year: 2026, month: 7, day: 7, hour: 7, minute: 7, second: 7))!
        let plainDate = tokyoCalendar.date(from: DateComponents(year: 2026, month: 8, day: 8, hour: 8, minute: 8, second: 8))!
        let lastYearDate = tokyoCalendar.date(from: DateComponents(year: 2025, month: 12, day: 31, hour: 23, minute: 59, second: 59))!
        try await addPhoto(creationDate: favoriteDate, isFavorite: true)
        try await addPhoto(creationDate: plainDate, isFavorite: false)
        try await addPhoto(creationDate: lastYearDate, isFavorite: false)

        let photos = await PhotoKitLibrary().photos(year: 2026, calendar: tokyoCalendar)

        #expect(photos.contains { $0.creationDate == favoriteDate && $0.isFavorite && !$0.isScreenshot })
        #expect(photos.contains { $0.creationDate == plainDate && !$0.isFavorite && !$0.isScreenshot })
        #expect(!photos.contains { $0.creationDate == lastYearDate })
        #expect(photos.allSatisfy { tokyoCalendar.component(.year, from: $0.creationDate) == 2026 })
    }

    /// PhotoKit の許可の状態をアプリの許可の状態に対応付ける。機能制限 (restricted) は拒否にまとめる
    @Test(arguments: [
        (PHAuthorizationStatus.authorized, PhotoLibraryAccess.authorized),
        (.limited, .limited),
        (.notDetermined, .notDetermined),
        (.denied, .denied),
        (.restricted, .denied),
    ])
    func mapsAuthorizationStatus(status: PHAuthorizationStatus, expected: PhotoLibraryAccess) {
        #expect(photoLibraryAccess(status: status) == expected)
    }
}
