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

/// 今年の写真の識別子を取る処理 (thisYearPhotoIdentifiers(now:calendar:limit:)) と、識別子から写真の画像を読む処理
/// (loadPhotoImage(localIdentifier:longEdgePixels:)) を、simulator の写真ライブラリで確かめるテスト。
/// PhotoKitLibraryTests と同じく、CI が写真へのアクセスを許可してから実行する。ほかのテストが写真を足さない 2021 年とその前後の撮影日時を使い、
/// 実行するたびに写真が増えても結果が変わらないよう、識別子ではなく撮影日時で確かめる
@Suite(.serialized)
struct ThisYearPhotoIdentifiersTests {
    /// 2021 年の最初の瞬間
    private let startOfYear = tokyoCalendar.date(from: DateComponents(year: 2021, month: 1, day: 1, hour: 0, minute: 0, second: 0))!
    /// 2021 年の途中
    private let middleOfYear = tokyoCalendar.date(from: DateComponents(year: 2021, month: 6, day: 15, hour: 12, minute: 0, second: 0))!
    /// 2020 年の最後の秒
    private let endOfLastYear = tokyoCalendar.date(from: DateComponents(year: 2020, month: 12, day: 31, hour: 23, minute: 59, second: 59))!
    /// 2022 年の最初の瞬間
    private let startOfNextYear = tokyoCalendar.date(from: DateComponents(year: 2022, month: 1, day: 1, hour: 0, minute: 0, second: 0))!
    /// 2021 年の中の、写真を取る時に渡す今の時刻
    private let now = tokyoCalendar.date(from: DateComponents(year: 2021, month: 3, day: 3, hour: 3))!
    /// 打ち切らずに全部を取る時の枚数の上限。テストを実行するたびに写真ライブラリの写真が増えても届かない大きさにしている
    private let unlimitedCount = 10_000

    /// 年の境目の前後と年の途中に撮った写真を、写真ライブラリに足す
    private func addPhotosAroundYear() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        for date in [endOfLastYear, startOfYear, middleOfYear, startOfNextYear] {
            try await addPhoto(creationDate: date, isFavorite: false)
        }
    }

    /// identifiers の写真の撮影日時を、identifiers の順に返す
    private func creationDates(identifiers: [String]) -> [Date?] {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        let datesByIdentifier = Dictionary(
            (0..<assets.count).map { (assets.object(at: $0).localIdentifier, assets.object(at: $0).creationDate) },
            uniquingKeysWith: { first, _ in first }
        )
        return identifiers.map { datesByIdentifier[$0] ?? nil }
    }

    /// 年の最初の瞬間に撮った写真を含め、前の年の最後の秒と次の年の最初の瞬間に撮った写真を含めず、撮影日時の新しい順に返す
    @Test func returnsPhotosOfThisYearNewestFirst() async throws {
        try await addPhotosAroundYear()

        let dates = creationDates(identifiers: thisYearPhotoIdentifiers(now: now, calendar: tokyoCalendar, limit: unlimitedCount))

        #expect(dates.contains(startOfYear))
        #expect(dates.contains(middleOfYear))
        #expect(!dates.contains(endOfLastYear))
        #expect(!dates.contains(startOfNextYear))
        let knownDates = dates.compactMap { $0 }
        #expect(knownDates.count == dates.count)
        #expect(knownDates.allSatisfy { tokyoCalendar.component(.year, from: $0) == 2021 })
        #expect(knownDates == knownDates.sorted(by: >))
    }

    /// limit 枚で打ち切り、撮影日時の新しいものから残す
    @Test func keepsNewestPhotosUpToLimit() async throws {
        try await addPhotosAroundYear()
        let allDates = creationDates(identifiers: thisYearPhotoIdentifiers(now: now, calendar: tokyoCalendar, limit: unlimitedCount))
        try #require(allDates.count >= 2)

        #expect(creationDates(identifiers: thisYearPhotoIdentifiers(now: now, calendar: tokyoCalendar, limit: 1)) == Array(allDates.prefix(1)))
        #expect(creationDates(identifiers: thisYearPhotoIdentifiers(now: now, calendar: tokyoCalendar, limit: 2)) == Array(allDates.prefix(2)))
    }

    /// 写真ライブラリに無い識別子は、assetNotFound を投げる
    @Test func throwsAssetNotFoundForUnknownIdentifier() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        await #expect(throws: PhotoImageLoadingError.assetNotFound) {
            try await loadPhotoImage(localIdentifier: "00000000-0000-0000-0000-000000000000/L0/001", longEdgePixels: 1024)
        }
    }
}
