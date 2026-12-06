import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 日本時間で year 年 month 月 day 日 hour 時 minute 分に撮った写真の情報
private func photo(year: Int = 2026, month: Int, day: Int = 15, hour: Int = 12, minute: Int = 0, isScreenshot: Bool = false) -> LibraryPhoto {
    LibraryPhoto(
        localIdentifier: "\(year)-\(month)-\(day)-\(hour)-\(minute)",
        creationDate: tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!,
        isFavorite: false,
        isScreenshot: isScreenshot
    )
}

/// 決まった許可の状態と写真の一覧を返す PhotoLibrary
private nonisolated struct FixedPhotoLibrary: PhotoLibrary {
    /// access() が返す許可の状態
    let fixedAccess: PhotoLibraryAccess
    /// photos(year:calendar:) が返す一覧
    let fixedPhotos: [LibraryPhoto]

    /// fixedAccess を返す
    func access() -> PhotoLibraryAccess { fixedAccess }

    /// fixedPhotos を返す。year と calendar は使わない
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto] { fixedPhotos }
}

/// 月ごとの写真の枚数を数える処理 (monthlyPhotoCounts・loadMonthlyPhotoCounts・loadRecapPages) のテスト
struct MonthlyPhotoCountsTests {
    @Test func countsPhotosIntoTwelveMonths() {
        #expect(
            monthlyPhotoCounts(photos: [photo(month: 1), photo(month: 1, day: 2), photo(month: 3), photo(month: 12)], year: 2026, calendar: tokyoCalendar)
                == [2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
    }

    /// 写真が無い時は 12 か月とも 0
    @Test func returnsTwelveZerosWithoutPhotos() {
        #expect(monthlyPhotoCounts(photos: [], year: 2026, calendar: tokyoCalendar) == Array(repeating: 0, count: 12))
    }

    /// 振り返る年でない写真は、年の境目の前後 1 分でも数えない
    @Test func ignoresPhotosOutsideYear() {
        #expect(
            monthlyPhotoCounts(
                photos: [
                    photo(year: 2025, month: 12, day: 31, hour: 23, minute: 59),
                    photo(year: 2026, month: 1, day: 1, hour: 0, minute: 0),
                    photo(year: 2026, month: 12, day: 31, hour: 23, minute: 59),
                    photo(year: 2027, month: 1, day: 1, hour: 0, minute: 0),
                ], year: 2026, calendar: tokyoCalendar) == [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
    }

    /// スクリーンショットは撮った写真ではないため数えない
    @Test func ignoresScreenshots() {
        #expect(
            monthlyPhotoCounts(photos: [photo(month: 5), photo(month: 5, day: 16, isScreenshot: true)], year: 2026, calendar: tokyoCalendar)
                == [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0])
    }

    /// 13 番目の月を持つ暦 (ヘブライ暦の 13 番目の月 Elul) の写真を渡しても落ちず、12 か月の枚数を返す
    @Test func thirteenthMonthOfCalendarIsNotCounted() throws {
        let hebrewCalendar = Calendar(identifier: .hebrew)
        let date = try #require(hebrewCalendar.date(from: DateComponents(year: 5786, month: 13, day: 1, hour: 12)))
        #expect(hebrewCalendar.component(.month, from: date) == 13)
        #expect(
            monthlyPhotoCounts(photos: [LibraryPhoto(localIdentifier: "elul", creationDate: date, isFavorite: false, isScreenshot: false)], year: 5786, calendar: hebrewCalendar)
                == Array(repeating: 0, count: 12))
    }

    /// 振り返りの暦は、端末の暦の設定によらずグレゴリオ暦で数える (ヘブライ暦で 13 番目の月になる 2026 年 8 月 14 日が 8 月になる)
    @Test func recapCalendarCountsGregorianMonths() throws {
        #expect(recapCalendar.identifier == .gregorian)
        #expect(
            monthlyPhotoCounts(
                photos: [LibraryPhoto(localIdentifier: "august", creationDate: try #require(recapCalendar.date(from: DateComponents(year: 2026, month: 8, day: 14, hour: 12))), isFavorite: false, isScreenshot: false)],
                year: 2026,
                calendar: recapCalendar
            )[7] == 1)
    }

    @Test(arguments: [PhotoLibraryAccess.authorized, .limited])
    func loadsCountsWhenReadable(access: PhotoLibraryAccess) async {
        #expect(
            await loadMonthlyPhotoCounts(library: FixedPhotoLibrary(fixedAccess: access, fixedPhotos: [photo(month: 2)]), year: 2026, calendar: tokyoCalendar)
                == [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test(arguments: [PhotoLibraryAccess.denied, .notDetermined])
    func returnsNilWhenNotReadable(access: PhotoLibraryAccess) async {
        #expect(await loadMonthlyPhotoCounts(library: FixedPhotoLibrary(fixedAccess: access, fixedPhotos: [photo(month: 2)]), year: 2026, calendar: tokyoCalendar) == nil)
        #expect(await loadRecapPages(library: FixedPhotoLibrary(fixedAccess: access, fixedPhotos: [photo(month: 2)]), year: 2026, calendar: tokyoCalendar) == nil)
    }

    /// 振り返りのページは、ページ 1 (1 年の枚数) とページ 2 (月ごとの枚数) の順
    @Test func recapPagesArePhotoCountThenMonthlyCounts() async throws {
        let pages = try #require(
            await loadRecapPages(library: FixedPhotoLibrary(fixedAccess: .authorized, fixedPhotos: [photo(month: 2), photo(month: 2, day: 3), photo(month: 7)]), year: 2026, calendar: tokyoCalendar))
        #expect(pages.count == 2)
        let photoCountPage = try #require(pages[0] as? PhotoCountPage)
        #expect(photoCountPage.year == 2026)
        #expect(photoCountPage.photoCount == 3)
        #expect(try #require(pages[1] as? MonthlyPhotoCountPage).monthlyCounts == [0, 2, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0])
    }

    /// 開発者メニューの見本の写真ライブラリは、見本の月ごとの枚数どおりの写真を返す
    @Test func samplePhotoLibraryMatchesSampleCounts() async {
        #expect(await loadMonthlyPhotoCounts(library: SampleRecapPhotoLibrary(), year: 2026, calendar: tokyoCalendar) == sampleRecapMonthlyPhotoCounts)
    }
}
