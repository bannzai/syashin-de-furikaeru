import Foundation

/// 日本時間のグレゴリオ暦。runner の時間帯によらず年と月の境目を固定するため
nonisolated let tokyoCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    return calendar
}()
