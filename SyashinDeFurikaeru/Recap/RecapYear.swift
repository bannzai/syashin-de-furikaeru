import Foundation

/// 開発者メニューの「今日を 1 月とみなす」を入れたか (Bool) を保存する、UserDefaults のキー
nonisolated let treatsTodayAsJanuaryUserDefaultsKey = "treatsTodayAsJanuary"

/// 今の日時 now の、振り返る年を返す。calendar で数えて 1 月の間は前の年、2 月〜12 月はその年
/// (年が明けても、12 月に作った振り返りを見返し、前の年の写真で作れるようにするため。https://github.com/bannzai/syashin-de-furikaeru/issues/164 )
nonisolated func recapYear(now: Date, calendar: Calendar) -> Int {
    calendar.component(.year, from: now) - (calendar.component(.month, from: now) == 1 ? 1 : 0)
}

/// アプリが今使う、振り返る年を返す。開発者メニューを入れたビルドで「今日を 1 月とみなす」が入っている時は、今日が今の年の 1 月だった時の年
func currentRecapYear() -> Int {
    currentRecapYear(now: .now, calendar: recapCalendar, userDefaults: .standard, hasDeveloperMenu: hasDeveloperMenu)
}

/// 今の日時 now の振り返る年を返す。userDefaults は「今日を 1 月とみなす」を保存してある場所。
/// hasDeveloperMenu が false の時 (開発者メニューの無いビルド) は、保存してある値を見ない (currentRecapTuning(userDefaults:hasDeveloperMenu:) と同じ理由)
nonisolated func currentRecapYear(now: Date, calendar: Calendar, userDefaults: UserDefaults, hasDeveloperMenu: Bool) -> Int {
    guard hasDeveloperMenu, userDefaults.bool(forKey: treatsTodayAsJanuaryUserDefaultsKey), let year = calendar.dateInterval(of: .year, for: now) else {
        return recapYear(now: now, calendar: calendar)
    }
    return recapYear(now: year.start, calendar: calendar)
}
