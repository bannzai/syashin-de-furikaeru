import Foundation

/// library から year 年の写真の情報を読み出し、振り返りのページの並び (ページ 1: 写真の枚数、ページ 2: 月ごとの枚数) を返す。
/// 写真へのアクセスの許可が無い時 (拒否・未決定) は nil を返す。最初の画面と開発者メニューの見本の両方がこの関数を通る
nonisolated func loadRecapPages(library: some PhotoLibrary, year: Int, calendar: Calendar) async -> [any RecapPage]? {
    guard let monthlyCounts = await loadMonthlyPhotoCounts(library: library, year: year, calendar: calendar) else {
        return nil
    }
    return [
        PhotoCountPage(year: year, photoCount: monthlyCounts.reduce(0, +)),
        MonthlyPhotoCountPage(year: year, monthlyCounts: monthlyCounts),
    ]
}

/// 開発者メニューの見本の月ごとの写真の枚数 (1 月から 12 月の順)。いちばん多い月 (8 月) が 1 つに決まり、少ない月と多い月の差が棒で見分けられる枚数にした
nonisolated let sampleRecapMonthlyPhotoCounts = [86, 64, 152, 210, 98, 77, 143, 265, 120, 91, 58, 134]

/// 開発者メニューで振り返りを見本で開く時の PhotoLibrary。どの年を求められても、月ごとに sampleRecapMonthlyPhotoCounts の枚数の写真 (その月の 1 日 12 時に撮った写真) を返す
nonisolated struct SampleRecapPhotoLibrary: PhotoLibrary {
    /// 見本はいつでも読めるものとして扱う
    func access() -> PhotoLibraryAccess {
        .authorized
    }

    /// year 年の月ごとに sampleRecapMonthlyPhotoCounts の枚数の写真を返す
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto] {
        sampleRecapMonthlyPhotoCounts.enumerated().flatMap { monthIndex, count in
            (0..<count).compactMap { photoIndex in
                calendar.date(from: DateComponents(year: year, month: monthIndex + 1, day: 1, hour: 12)).map {
                    LibraryPhoto(localIdentifier: "sample-\(monthIndex + 1)-\(photoIndex)", creationDate: $0, isFavorite: false, isScreenshot: false)
                }
            }
        }
    }
}
