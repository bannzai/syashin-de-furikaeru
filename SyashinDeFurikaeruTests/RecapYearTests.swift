import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 日本時間の year 年 month 月 day 日 hour 時 minute 分
private func tokyoDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
    tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// 振り返る年を決める処理 (recapYear(now:calendar:)) と、開発者メニューの「今日を 1 月とみなす」を足した処理 (currentRecapYear(now:calendar:userDefaults:hasDeveloperMenu:)) のテスト
struct RecapYearTests {
    /// テストごとに別の保存先 (ほかのテストとアプリの保存を混ぜないため)
    private let userDefaults = UserDefaults(suiteName: "RecapYearTests-\(UUID().uuidString)")!

    /// 1 月の間は前の年、2 月 1 日 0:00 からはその年になる
    @Test(arguments: [
        (tokyoDate(year: 2026, month: 2, day: 1, hour: 0, minute: 0), 2026),
        (tokyoDate(year: 2026, month: 12, day: 31, hour: 23, minute: 59), 2026),
        (tokyoDate(year: 2027, month: 1, day: 1, hour: 0, minute: 0), 2026),
        (tokyoDate(year: 2027, month: 1, day: 31, hour: 23, minute: 59), 2026),
        (tokyoDate(year: 2027, month: 2, day: 1, hour: 0, minute: 0), 2027),
    ])
    func showsPreviousYearDuringJanuary(now: Date, expected: Int) {
        #expect(recapYear(now: now, calendar: tokyoCalendar) == expected)
        #expect(currentRecapYear(now: now, calendar: tokyoCalendar, userDefaults: userDefaults, hasDeveloperMenu: true) == expected)
    }

    /// 1 月かどうかは calendar の時間帯で数える (日本の 2 月 1 日 0:00 は、協定世界時ではまだ 1 月 31 日)
    @Test func usesTimeZoneOfCalendar() {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = .gmt
        #expect(recapYear(now: tokyoDate(year: 2027, month: 2, day: 1, hour: 0, minute: 0), calendar: utcCalendar) == 2026)
    }

    /// 「今日を 1 月とみなす」が入っている時は、1 月でなくても前の年になる。本当に 1 月の時は 2 年前にならない
    @Test(arguments: [
        (tokyoDate(year: 2026, month: 12, day: 25, hour: 12, minute: 0), 2025),
        (tokyoDate(year: 2027, month: 1, day: 15, hour: 12, minute: 0), 2026),
    ])
    func treatsTodayAsJanuary(now: Date, expected: Int) {
        userDefaults.set(true, forKey: treatsTodayAsJanuaryUserDefaultsKey)
        #expect(currentRecapYear(now: now, calendar: tokyoCalendar, userDefaults: userDefaults, hasDeveloperMenu: true) == expected)
    }

    /// 開発者メニューの無いビルドでは、保存してある「今日を 1 月とみなす」を見ない
    @Test func ignoresSavedValueWithoutDeveloperMenu() {
        userDefaults.set(true, forKey: treatsTodayAsJanuaryUserDefaultsKey)
        #expect(
            currentRecapYear(now: tokyoDate(year: 2026, month: 12, day: 25, hour: 12, minute: 0), calendar: tokyoCalendar, userDefaults: userDefaults, hasDeveloperMenu: false) == 2026
        )
    }
}

/// 1 月は前の年の写真を見せるため、画面の文言と PCC に渡す指示文が写真の年を「今年」「this year」と呼ばないことのテスト
struct RecapYearWordingTests {
    /// アプリに入った翻訳 (Localizable と InfoPlist) の、全部の英語と日本語の文
    @Test(arguments: ["en", "ja"], ["Localizable", "InfoPlist"])
    func bundledTextsDoNotSayThisYear(language: String, table: String) throws {
        let localizationBundle = try #require(Bundle.main.path(forResource: language, ofType: "lproj").flatMap { Bundle(path: $0) })
        // 複数形で分かれる文は .stringsdict に入るため、両方を見る (片方しか無い時があるため、読めたファイルだけを見る)
        let texts = ["strings", "stringsdict"].compactMap { fileExtension in
            localizationBundle.url(forResource: table, withExtension: fileExtension).flatMap { NSDictionary(contentsOf: $0) }.map { String(describing: $0.allValues.map(allTexts)) }
        }
        try #require(!texts.isEmpty)
        for text in texts {
            #expect(!text.localizedCaseInsensitiveContains("this year"))
            #expect(!text.contains("今年"))
        }
    }

    /// value (文か、文を入れ子に持つ辞書) に入っている文を全部返す
    private func allTexts(value: Any) -> [String] {
        if let dictionary = value as? [String: Any] { return dictionary.values.flatMap(allTexts) }
        return (value as? String).map { [$0] } ?? []
    }

    /// 指示文は、例と説明で「今年」を使わず、使わないことを PCC に頼む
    @Test(arguments: [RecapTuning.standard.commentInstructions, RecapTuning.standard.yearCommentInstructions])
    func instructionsForbidThisYear(instructions: String) {
        #expect(instructions.contains("「今年」とは書かず"))
        #expect(!instructions.replacingOccurrences(of: "「今年」とは書かず", with: "").contains("今年"))
    }
}
