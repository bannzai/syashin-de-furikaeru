import Foundation

/// photos のうち、calendar で数えて year 年に撮った写真の枚数を、1 月から 12 月の順に 12 個並べて返す。写真が無い月は 0。
/// スクリーンショットは数えない (撮った写真ではないため。documents/DIRECTION.md「決めたこと」2026-12-06 の振り返りの枚数の行)
nonisolated func monthlyPhotoCounts(photos: [LibraryPhoto], year: Int, calendar: Calendar) -> [Int] {
    var counts = Array(repeating: 0, count: 12)
    for photo in photos where !photo.isScreenshot && calendar.component(.year, from: photo.creationDate) == year {
        counts[calendar.component(.month, from: photo.creationDate) - 1] += 1
    }
    return counts
}

/// library から year 年の写真の情報を読み出し、月ごとの枚数 (monthlyPhotoCounts) を返す。写真へのアクセスの許可が無い時 (拒否・未決定) は読み出さずに nil を返す
nonisolated func loadMonthlyPhotoCounts(library: some PhotoLibrary, year: Int, calendar: Calendar) async -> [Int]? {
    switch library.access() {
    case .authorized, .limited:
        await monthlyPhotoCounts(photos: library.photos(year: year, calendar: calendar), year: year, calendar: calendar)
    case .denied, .notDetermined:
        nil
    }
}

/// monthlyCounts (1 月から 12 月の順の枚数) のうち、いちばん多い月 (1〜12) を返す。同じ枚数の月が並ぶ時は早い月。どの月も 0 枚の時は nil
nonisolated func busiestMonth(monthlyCounts: [Int]) -> Int? {
    guard let maximum = monthlyCounts.max(), maximum > 0, let index = monthlyCounts.firstIndex(of: maximum) else {
        return nil
    }
    return index + 1
}
