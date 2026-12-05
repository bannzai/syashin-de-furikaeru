import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 年ごとに決まった見本の一覧を返す PhotoLibrary
private nonisolated struct SamplePhotoLibrary: PhotoLibrary {
    /// access() が返す許可の状態
    let sampleAccess: PhotoLibraryAccess
    /// photos(year:calendar:) が年ごとに返す見本の一覧
    let samplePhotosByYear: [Int: [LibraryPhoto]]

    /// sampleAccess を返す
    func access() -> PhotoLibraryAccess { sampleAccess }

    /// samplePhotosByYear の year 年の一覧を返す。無い年は空の一覧。calendar は使わない
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto] { samplePhotosByYear[year] ?? [] }
}

/// 2026 年 month 月 1 日 12 時 (日本時間) に撮った写真の情報
private func photo(identifier: String, month: Int, isScreenshot: Bool = false) -> LibraryPhoto {
    LibraryPhoto(
        localIdentifier: identifier,
        creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: 1, hour: 12))!,
        isFavorite: false,
        isScreenshot: isScreenshot
    )
}

/// 2026 年の見本の一覧。スクリーンショットが 1 枚入っている
private let samplePhotos2026 = [
    photo(identifier: "january", month: 1),
    photo(identifier: "februaryScreenshot", month: 2, isScreenshot: true),
    photo(identifier: "march", month: 3),
]

/// 写真ライブラリを読み出して候補を選ぶ処理 (loadCandidates(library:tuning:year:calendar:)) のテスト
struct PhotoLibraryTests {
    /// 読める許可がある時は、求めた年の写真から候補を選ぶ
    @Test(arguments: [PhotoLibraryAccess.authorized, .limited])
    func selectsCandidatesFromRequestedYearWhenReadable(access: PhotoLibraryAccess) async {
        #expect(
            await loadCandidates(
                library: SamplePhotoLibrary(
                    sampleAccess: access,
                    samplePhotosByYear: [2026: samplePhotos2026, 2025: [photo(identifier: "otherYearList", month: 6)]]
                ), tuning: .standard, year: 2026, calendar: tokyoCalendar) == ["january", "march"])
    }

    /// 読める許可が無い時は空の一覧を返す
    @Test(arguments: [PhotoLibraryAccess.denied, .notDetermined])
    func returnsEmptyWithoutAccess(access: PhotoLibraryAccess) async {
        #expect(await loadCandidates(library: SamplePhotoLibrary(sampleAccess: access, samplePhotosByYear: [2026: samplePhotos2026]), tuning: .standard, year: 2026, calendar: tokyoCalendar).isEmpty)
    }

    /// 渡した調整する値で候補を選ぶ
    @Test func passesTuningToSelection() async {
        var tuning = RecapTuning.standard
        tuning.excludesScreenshots = false
        #expect(await loadCandidates(library: SamplePhotoLibrary(sampleAccess: .authorized, samplePhotosByYear: [2026: samplePhotos2026]), tuning: tuning, year: 2026, calendar: tokyoCalendar) == ["january", "februaryScreenshot", "march"])
    }
}
