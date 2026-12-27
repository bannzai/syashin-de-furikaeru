import Foundation

/// 開発者メニューの「今日を 1 月とみなす」を入れたか (Bool) を保存する、UserDefaults のキー
nonisolated let treatsTodayAsJanuaryUserDefaultsKey = "treatsTodayAsJanuary"

/// 「今日を 1 月とみなす」を 1 度も変えていない時の値
// false: 入れるまでは、開発者メニューの無いビルドと同じ年を見せるため
nonisolated let treatsTodayAsJanuaryDefaultValue = false

/// 今の日時 now の、振り返る年を返す。calendar で数えて 1 月の間は前の年、2 月〜12 月はその年
/// (年が明けても、12 月に作った振り返りを見返し、前の年の写真で作れるようにするため。https://github.com/bannzai/syashin-de-furikaeru/issues/164 )
nonisolated func recapYear(now: Date, calendar: Calendar) -> Int {
    calendar.component(.year, from: now) - (calendar.component(.month, from: now) == 1 ? 1 : 0)
}

/// アプリが今使う、振り返る年を返す。開発者メニューを入れたビルドで「今日を 1 月とみなす」が入っている時は、今日が今の年の 1 月だった時の年
func currentRecapYear() -> Int {
    currentRecapYear(treatsTodayAsJanuary: UserDefaults.standard.object(forKey: treatsTodayAsJanuaryUserDefaultsKey) as? Bool ?? treatsTodayAsJanuaryDefaultValue)
}

/// 「今日を 1 月とみなす」の値 treatsTodayAsJanuary を呼び出し元が渡す currentRecapYear()。値が変わったら描き直す画面が、@AppStorage で読んだ値を渡して使う
/// (body の中で読まない @AppStorage は、値が変わっても画面を描き直さなかったため。2026-12-25 に simulator で確かめた)
func currentRecapYear(treatsTodayAsJanuary: Bool) -> Int {
    currentRecapYear(now: .now, calendar: recapCalendar, treatsTodayAsJanuary: treatsTodayAsJanuary, hasDeveloperMenu: hasDeveloperMenu)
}

/// 今の日時 now の振り返る年を返す。treatsTodayAsJanuary が true の時は、今日が now の年の 1 月だった時の年。
/// hasDeveloperMenu が false の時 (開発者メニューの無いビルド) は treatsTodayAsJanuary を見ない (currentRecapTuning(userDefaults:hasDeveloperMenu:) と同じ理由)
nonisolated func currentRecapYear(now: Date, calendar: Calendar, treatsTodayAsJanuary: Bool, hasDeveloperMenu: Bool) -> Int {
    guard hasDeveloperMenu, treatsTodayAsJanuary, let yearInterval = calendar.dateInterval(of: .year, for: now) else {
        return recapYear(now: now, calendar: calendar)
    }
    return recapYear(now: yearInterval.start, calendar: calendar)
}

/// PCC が書いた文 text の「今年」を、振り返る年 year の数 (「2026 年」) に読み替えて返す。
/// 指示文で「今年」を禁じる前に作った文と、指示に従わなかった文を、年が明けてから見返しても別の年を指さないようにするため。
/// 指示文と同じ「この 1 年」にしないのは、「今年初の」「今年3回目の」のように続く語によって助詞を補う必要があり、PCC が書く語を数え切れないため
/// 「今年度」と、「今」の直後に「年越し」「年賀状」等が続く「今年越しそばを食べています」のような文は、「今年」という語ではないため変えない。
/// 変えないのは、続く字から「今年」ではないと分かる並びだけで、ほかはすべて読み替える。
/// 「今年越し終えた」と「年越しライブ」、「今年中」と園の「年中さん」のように、字の並びで見分けられない語を変えない側に入れると、「今年」の文が読み替わらずに残るため
nonisolated func textWithoutThisYear(text: String, year: Int) -> String {
    text.replacingOccurrences(of: "今年(?!度|越し(?:そば|蕎麦|うどん|[のをもでへ]|は(?![じし])|に(?!く)|が(?!た)|と(?!いた|く)|や(?!す)|だ(?![しす])|から|まで|[\\s\\p{P}]|$)|賀(?:状|はがき|ハガキ|葉書))", with: "\(year) 年", options: .regularExpression)
}

/// yearEvaluations の賞の名前・講評・1 年のひとことを、画面に出す文 (textWithoutThisYear) にして返す。保存してある評価は書き換えない
nonisolated func yearEvaluationsWithoutThisYear(yearEvaluations: YearEvaluations) -> YearEvaluations {
    YearEvaluations(
        year: yearEvaluations.year,
        evaluations: yearEvaluations.evaluations.map {
            PhotoEvaluation(
                assetLocalIdentifier: $0.assetLocalIdentifier,
                score: $0.score,
                awardTitle: textWithoutThisYear(text: $0.awardTitle, year: yearEvaluations.year),
                comment: textWithoutThisYear(text: $0.comment, year: yearEvaluations.year),
                evaluatedAt: $0.evaluatedAt,
                capturedAt: $0.capturedAt
            )
        },
        refusedAssetLocalIdentifiers: yearEvaluations.refusedAssetLocalIdentifiers,
        selectedHighlightAssetLocalIdentifiers: yearEvaluations.selectedHighlightAssetLocalIdentifiers,
        yearComment: yearEvaluations.yearComment.map {
            YearComment(text: textWithoutThisYear(text: $0.text, year: yearEvaluations.year), highlightAssetLocalIdentifiers: $0.highlightAssetLocalIdentifiers, requestedAt: $0.requestedAt)
        }
    )
}
