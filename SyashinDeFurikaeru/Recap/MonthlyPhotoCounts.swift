import Foundation

/// 振り返りの年と月を数える暦。端末の暦の設定によらずグレゴリオ暦 (1 年が 12 か月) にし、時間帯と言語 (月の名前) は端末に合わせる。
/// 端末の暦がヘブライ暦・エチオピア暦のように 13 番目の月を持つ時も、ページ 2 の 12 本の棒と同じ数え方になるようにするため
nonisolated var recapCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    calendar.locale = .autoupdatingCurrent
    return calendar
}

/// photos のうち、calendar で数えて year 年に撮った写真の枚数を、1 月から 12 月の順に 12 個並べて返す。写真が無い月は 0。
/// スクリーンショットは数えない (撮った写真ではないため。documents/DIRECTION.md「決めたこと」2026-12-06 の振り返りの枚数の行)。
/// 12 か月より多い月を持つ暦を渡された時は、13 番目以降の月の写真を数えない (ページ 2 は 12 本の棒だけを描くため。振り返りの画面は recapCalendar を渡す)
nonisolated func monthlyPhotoCounts(photos: [LibraryPhoto], year: Int, calendar: Calendar) -> [Int] {
    var counts = Array(repeating: 0, count: 12)
    for photo in photos where !photo.isScreenshot && calendar.component(.year, from: photo.creationDate) == year {
        let monthIndex = calendar.component(.month, from: photo.creationDate) - 1
        if counts.indices.contains(monthIndex) {
            counts[monthIndex] += 1
        }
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
