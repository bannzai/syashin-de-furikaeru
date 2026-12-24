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
    currentRecapYear(treatsTodayAsJanuary: UserDefaults.standard.bool(forKey: treatsTodayAsJanuaryUserDefaultsKey))
}

/// 「今日を 1 月とみなす」の値 treatsTodayAsJanuary を呼び出し元が渡す currentRecapYear()。値が変わったら描き直す画面が、@AppStorage で読んだ値を渡して使う
/// (body の中で読まない @AppStorage は、値が変わっても画面を描き直さなかったため。2026-12-25 に simulator で確かめた)
func currentRecapYear(treatsTodayAsJanuary: Bool) -> Int {
    currentRecapYear(now: .now, calendar: recapCalendar, treatsTodayAsJanuary: treatsTodayAsJanuary, hasDeveloperMenu: hasDeveloperMenu)
}

/// 今の日時 now の振り返る年を返す。treatsTodayAsJanuary が true の時は、今日が now の年の 1 月だった時の年。
/// hasDeveloperMenu が false の時 (開発者メニューの無いビルド) は treatsTodayAsJanuary を見ない (currentRecapTuning(userDefaults:hasDeveloperMenu:) と同じ理由)
nonisolated func currentRecapYear(now: Date, calendar: Calendar, treatsTodayAsJanuary: Bool, hasDeveloperMenu: Bool) -> Int {
    guard hasDeveloperMenu, treatsTodayAsJanuary, let year = calendar.dateInterval(of: .year, for: now) else {
        return recapYear(now: now, calendar: calendar)
    }
    return recapYear(now: year.start, calendar: calendar)
}
