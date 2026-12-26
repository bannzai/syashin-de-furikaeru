import Foundation
import Photos
import Testing

@testable import SyashinDeFurikaeru

/// 日本時間の year 年 month 月 day 日 hour 時 minute 分
private nonisolated func tokyoDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
    tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// 振り返る年を決める処理 (recapYear(now:calendar:)) と、開発者メニューの「今日を 1 月とみなす」を足した処理 (currentRecapYear(now:calendar:treatsTodayAsJanuary:hasDeveloperMenu:)) のテスト
struct RecapYearTests {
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
        #expect(currentRecapYear(now: now, calendar: tokyoCalendar, treatsTodayAsJanuary: false, hasDeveloperMenu: true) == expected)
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
        #expect(currentRecapYear(now: now, calendar: tokyoCalendar, treatsTodayAsJanuary: true, hasDeveloperMenu: true) == expected)
    }

    /// 開発者メニューの無いビルドでは、「今日を 1 月とみなす」を見ない
    @Test func ignoresTreatsTodayAsJanuaryWithoutDeveloperMenu() {
        #expect(
            currentRecapYear(now: tokyoDate(year: 2026, month: 12, day: 25, hour: 12, minute: 0), calendar: tokyoCalendar, treatsTodayAsJanuary: true, hasDeveloperMenu: false) == 2026
        )
    }
}

/// 保存してある「今日を 1 月とみなす」を読む処理のテスト。アプリと同じ保存先 (UserDefaults.standard) を書き換えるため、1 つずつ実行し、終わったら消す
@MainActor @Suite(.serialized)
struct SavedTreatsTodayAsJanuaryTests {
    /// 保存してある値 (nil は 1 度も変えていない時) に合う年を返す
    @Test(arguments: [nil, false, true])
    func currentRecapYearReadsSavedValue(savedValue: Bool?) {
        UserDefaults.standard.set(savedValue, forKey: treatsTodayAsJanuaryUserDefaultsKey)
        defer { UserDefaults.standard.removeObject(forKey: treatsTodayAsJanuaryUserDefaultsKey) }
        #expect(currentRecapYear() == (savedValue == true ? recapCalendar.component(.year, from: .now) - 1 : recapYear(now: .now, calendar: recapCalendar)))
    }

    /// PCC の実測の候補は、既定の読み出しでも振り返る年の写真から選ぶ (CI がテストの前に写真へのアクセスを許可する)
    @Test func candidatesComeFromRecapYear() async throws {
        UserDefaults.standard.set(true, forKey: treatsTodayAsJanuaryUserDefaultsKey)
        defer { UserDefaults.standard.removeObject(forKey: treatsTodayAsJanuaryUserDefaultsKey) }
        try #require(PhotoKitLibrary().access() == .authorized)
        let previousYear = recapCalendar.component(.year, from: .now) - 1
        try await addPhoto(creationDate: try #require(recapCalendar.date(from: DateComponents(year: previousYear, month: 5, day: 5, hour: 5))), isFavorite: false)

        // 10_000: テストを実行するたびに写真が増えても打ち切られない大きさ
        let assets = PHAsset.fetchAssets(
            withLocalIdentifiers: try #require(await candidatePhotoIdentifiers(usesSamplePhotos: false, candidateCount: 10_000, requestAuthorization: { .authorized })),
            options: nil
        )
        #expect(assets.count > 0)
        #expect((0..<assets.count).allSatisfy { assets.object(at: $0).creationDate.map { recapCalendar.component(.year, from: $0) } == previousYear })
    }
}

/// 1 月は前の年の写真を見せるため、画面の文言と PCC に渡す指示文が写真の年を「今年」「this year」と呼ばないことのテスト
struct RecapYearWordingTests {
    /// アプリに入った翻訳 (Localizable と InfoPlist) の、全部の英語と日本語の文。
    /// 英語の多くはキーがそのまま画面の文で、en.lproj には値が入らないため、ja.lproj のキーで見る
    @Test(arguments: ["en", "ja"], ["Localizable", "InfoPlist"])
    func bundledTextsDoNotSayThisYear(language: String, table: String) throws {
        let localizationBundle = try #require(Bundle.main.path(forResource: language, ofType: "lproj").flatMap { Bundle(path: $0) })
        // 複数形で分かれる文は .stringsdict に入るため、両方を見る (片方しか無い時があるため、読めたファイルだけを見る)
        let texts = ["strings", "stringsdict"].flatMap { fileExtension in
            localizationBundle.url(forResource: table, withExtension: fileExtension).flatMap { NSDictionary(contentsOf: $0) }.map(allTexts) ?? []
        }
        try #require(!texts.isEmpty)
        #expect(texts.filter { $0.localizedCaseInsensitiveContains("this year") || $0.contains("今年") } == [])
    }

    /// value (文か、文を入れ子に持つ辞書) に入っている文と、辞書のキーを全部返す
    private func allTexts(value: Any) -> [String] {
        if let dictionary = value as? [String: Any] { return dictionary.flatMap { [$0.key] + allTexts(value: $0.value) } }
        return (value as? String).map { [$0] } ?? []
    }

    /// PCC が書いた文の「今年」を振り返る年の数に読み替え、「今」の直後に「年」で始まる別の語が続く文と、ほかの文は変えない
    @Test(arguments: [
        ("今年いちばんの寄り道で賞", "2026 年いちばんの寄り道で賞"),
        ("今年は食べて、今年も寝た。", "2026 年は食べて、2026 年も寝た。"),
        ("今年初の海で賞", "2026 年初の海で賞"),
        ("今年一年、よく歩いた。", "2026 年一年、よく歩いた。"),
        ("今年3回目の海", "2026 年3回目の海"),
        ("今年度いちばんの笑顔", "今年度いちばんの笑顔"),
        ("寄り道で賞", "寄り道で賞"),
        ("今年越しそばを食べています", "今年越しそばを食べています"),
        ("今年越し蕎麦を待っています", "今年越し蕎麦を待っています"),
        ("今年越しうどんを食べています", "今年越しうどんを食べています"),
        ("今年越しの鐘を聞いています", "今年越しの鐘を聞いています"),
        ("今年越しを迎えています", "今年越しを迎えています"),
        ("今年越しに備えています", "今年越しに備えています"),
        ("今年越しが楽しみです", "今年越しが楽しみです"),
        ("今年越しも一緒です", "今年越しも一緒です"),
        ("今年越しで集まっています", "今年越しで集まっています"),
        ("今年越しと初詣", "今年越しと初詣"),
        ("今年越しへ向かう夜", "今年越しへ向かう夜"),
        ("今年越し、家族で集まる", "今年越し、家族で集まる"),
        ("今年越し。", "今年越し。"),
        ("今年越し！", "今年越し！"),
        ("今年越し？", "今年越し？"),
        ("「今年越し」", "「今年越し」"),
        ("今年越しまで起きています", "今年越しまで起きています"),
        ("今年越しから走っています", "今年越しから走っています"),
        ("今年越しは家族と一緒です", "今年越しは家族と一緒です"),
        ("今年越しや初詣", "今年越しや初詣"),
        ("今年越しだ", "今年越しだ"),
        ("今年越しといえばそば", "今年越しといえばそば"),
        ("今年越し\n家族で集まる", "今年越し\n家族で集まる"),
        ("今年越し…", "今年越し…"),
        ("今年越し", "今年越し"),
        ("今年賀状を書いています", "今年賀状を書いています"),
        ("今年賀はがきを選んでいます", "今年賀はがきを選んでいます"),
        ("今年賀ハガキを選んでいます", "今年賀ハガキを選んでいます"),
        ("今年賀葉書を選んでいます", "今年賀葉書を選んでいます"),
        ("今年越してきた街", "2026 年越してきた街"),
        ("今年越した家", "2026 年越した家"),
        ("今年越しました", "2026 年越しました"),
        ("今年越しませんでした", "2026 年越しませんでした"),
        ("今年越し終えた新居", "2026 年越し終えた新居"),
        ("今年越しはじめた街", "2026 年越しはじめた街"),
        ("今年越しはしたものの", "2026 年越しはしたものの"),
        ("今年越しにくかった坂", "2026 年越しにくかった坂"),
        ("今年越しがたい壁", "2026 年越しがたい壁"),
        ("今年越しといた家", "2026 年越しといた家"),
        ("今年越しとく家", "2026 年越しとく家"),
        ("今年越しやすかった坂", "2026 年越しやすかった坂"),
        ("今年越しだした家", "2026 年越しだした家"),
        ("今年越しだす家", "2026 年越しだす家"),
        ("今年賀茂川を歩いた", "2026 年賀茂川を歩いた"),
        ("今年中組体操をがんばった", "2026 年中組体操をがんばった"),
        ("今年中さんざん歩いた", "2026 年中さんざん歩いた"),
        ("今年長男が生まれた", "2026 年長男が生まれた"),
        ("今年長さんのクラスです", "2026 年長さんのクラスです"),
        ("今年輪になって踊った", "2026 年輪になって踊った"),
        ("今年", "2026 年"),
        ("今年越しそばを食べて、今年も終わる。", "今年越しそばを食べて、2026 年も終わる。"),
        ("", ""),
    ])
    func replacesThisYear(text: String, expected: String) {
        #expect(textWithoutThisYear(text: text, year: 2026) == expected)
    }

    /// 指示文は、使わないことを PCC に頼む文 (渡す一覧に「今年」がある時の断りを含む) のほかでは「今年」を使わない
    @Test(arguments: [RecapTuning.standard.commentInstructions, RecapTuning.standard.yearCommentInstructions])
    func instructionsForbidThisYear(instructions: String) {
        #expect(instructions.contains("「今年」とは書かず"))
        #expect(!instructions.replacingOccurrences(of: "一覧に「今年」とあっても", with: "").replacingOccurrences(of: "「今年」とは書かず", with: "").contains("今年"))
    }
}
