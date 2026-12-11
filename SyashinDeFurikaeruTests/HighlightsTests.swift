import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 2026-01-01 00:00 UTC。テストの時刻の起点
private let startOf2026 = Date(timeIntervalSince1970: 1_767_225_600)

/// identifier の写真に score の点数が付いた評価を作る。撮った日時は東京の 2026 年 month 月 day 日 12 時、評価が返った時刻は起点から secondsAfterStart 秒後
/// month の既定 1: 撮った月を見ないテストでは、全件を同じ月 (年の最初の月) に入れるため
/// day の既定 15: 撮った日を見ないテストで、月の初日・末日の境から離れた月の中ほどの日にするため
/// secondsAfterStart の既定 0: 評価の順序を見ないテストでは、全件を同じ時刻 (起点) にするため
private func evaluation(identifier: String, score: Int, month: Int = 1, day: Int = 15, secondsAfterStart: TimeInterval = 0) -> PhotoEvaluation {
    PhotoEvaluation(
        assetLocalIdentifier: identifier,
        score: score,
        awardTitle: "賞 \(identifier)",
        comment: "講評",
        evaluatedAt: startOf2026.addingTimeInterval(secondsAfterStart),
        capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    )
}

/// 月ごとのハイライトを作る処理 (monthlyHighlights) のテスト
struct MonthlyHighlightsTests {
    /// 撮った月で分かれ、1 月から 12 月の順の 12 個になり、評価の無い月は空
    @Test func splitsByCapturedMonthAndLeavesEmptyMonths() {
        let result = monthlyHighlights(
            evaluations: [
                evaluation(identifier: "march", score: 50, month: 3),
                evaluation(identifier: "january", score: 50, month: 1),
                evaluation(identifier: "december", score: 50, month: 12),
            ],
            monthlyHighlightCount: 5,
            calendar: tokyoCalendar
        )
        #expect(result.count == 12)
        #expect(result.map { $0.map(\.assetLocalIdentifier) } == [["january"], [], ["march"], [], [], [], [], [], [], [], [], ["december"]])
    }

    /// 月の中は点数の高い順で、monthlyHighlightCount 枚を超えない
    @Test func takesHighestScoresUpToCountInEachMonth() {
        let result = monthlyHighlights(
            evaluations: [
                evaluation(identifier: "low", score: 10, month: 4, day: 1),
                evaluation(identifier: "high", score: 90, month: 4, day: 2),
                evaluation(identifier: "middle", score: 50, month: 4, day: 3),
                evaluation(identifier: "other-month", score: 1, month: 5),
            ],
            monthlyHighlightCount: 2,
            calendar: tokyoCalendar
        )
        #expect(result[3].map(\.assetLocalIdentifier) == ["high", "middle"])
        #expect(result[4].map(\.assetLocalIdentifier) == ["other-month"])
    }

    /// 撮った月は calendar の時刻で数える (UTC では 1 月 31 日でも、東京で 2 月 1 日なら 2 月に入る)
    @Test func usesCalendarTimeZoneForMonth() {
        let capturedInTokyoFebruary = PhotoEvaluation(
            assetLocalIdentifier: "boundary",
            score: 50,
            awardTitle: "賞",
            comment: "講評",
            evaluatedAt: startOf2026,
            capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: 2, day: 1, hour: 3))!
        )
        #expect(monthlyHighlights(evaluations: [capturedInTokyoFebruary], monthlyHighlightCount: 5, calendar: tokyoCalendar)[1] == [capturedInTokyoFebruary])
    }

    /// 枚数が 0 以下の時は、どの月も空
    @Test func nonPositiveCountGivesEmptyMonths() {
        #expect(monthlyHighlights(evaluations: [evaluation(identifier: "a", score: 50)], monthlyHighlightCount: 0, calendar: tokyoCalendar).allSatisfy { $0.isEmpty })
        #expect(monthlyHighlights(evaluations: [evaluation(identifier: "a", score: 50)], monthlyHighlightCount: -1, calendar: tokyoCalendar).allSatisfy { $0.isEmpty })
    }
}

/// 1 年のハイライト (12 選) を作る処理 (yearHighlights) のテスト
struct YearHighlightsTests {
    /// 点数がばらばらの 5 枚の評価
    private let evaluations = [
        evaluation(identifier: "s10", score: 10),
        evaluation(identifier: "s90", score: 90),
        evaluation(identifier: "s50", score: 50),
        evaluation(identifier: "s70", score: 70),
        evaluation(identifier: "s30", score: 30),
    ]

    /// 入れ替えていない時は、点数の高い順に highlightCount 枚
    @Test func withoutSelectionTakesHighestScores() {
        #expect(yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: 3).map(\.assetLocalIdentifier) == ["s90", "s70", "s50"])
    }

    /// 入れ替えた並びが、点数によらずその順のまま先頭に来る
    @Test func selectionComesFirstInItsOrder() {
        #expect(
            yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: ["s10", "s30", "s90"], highlightCount: 3).map(\.assetLocalIdentifier)
                == ["s10", "s30", "s90"]
        )
    }

    /// 入れ替えた並びが枚数に足りない時は、残りの評価を点数の高い順に後ろへ足す (入れ替えた並びにある写真は足さない)
    @Test func fillsShortSelectionWithHighestScores() {
        #expect(
            yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: ["s10", "s90"], highlightCount: 4).map(\.assetLocalIdentifier)
                == ["s10", "s90", "s70", "s50"]
        )
    }

    /// 枚数より多い並びは、先頭から枚数だけになる
    @Test func longSelectionIsCutFromHead() {
        #expect(
            yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: ["s10", "s30", "s50", "s70"], highlightCount: 2).map(\.assetLocalIdentifier)
                == ["s10", "s30"]
        )
    }

    /// 評価に無い写真 (写真ライブラリから消された写真) と、並びの中で重なった写真は除かれ、空いた分は点数の高い順で埋まる
    @Test func dropsPhotosWithoutEvaluationAndDuplicates() {
        #expect(
            yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: ["deleted", "s10", "s10"], highlightCount: 3).map(\.assetLocalIdentifier)
                == ["s10", "s90", "s70"]
        )
    }

    /// 点数が同じ評価の順は、評価の並び順や評価が返った時刻によらず、撮った日時の早い順・識別子の順で決まる
    @Test func sameScoreOrderIsStable() {
        let sameScore = [
            evaluation(identifier: "b-later-day", score: 70, day: 20, secondsAfterStart: 0),
            evaluation(identifier: "c-same-day", score: 70, day: 10, secondsAfterStart: 5),
            evaluation(identifier: "a-same-day", score: 70, day: 10, secondsAfterStart: 9),
        ]
        let expected = ["a-same-day", "c-same-day", "b-later-day"]
        #expect(yearHighlights(evaluations: sameScore, selectedAssetLocalIdentifiers: nil, highlightCount: 3).map(\.assetLocalIdentifier) == expected)
        #expect(yearHighlights(evaluations: sameScore.reversed(), selectedAssetLocalIdentifiers: nil, highlightCount: 3).map(\.assetLocalIdentifier) == expected)
    }

    /// 枚数が 0 以下・評価が無い時は空
    @Test func emptyForNonPositiveCountOrNoEvaluations() {
        #expect(yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: ["s10"], highlightCount: 0).isEmpty)
        #expect(yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: -1).isEmpty)
        #expect(yearHighlights(evaluations: [], selectedAssetLocalIdentifiers: ["s10"], highlightCount: 12).isEmpty)
    }

    /// 12 選の index 番目を入れ替えた並びは、その位置だけが変わる。範囲の外の位置は並びを変えない
    @Test func swapReplacesOnlyTheChosenPosition() {
        let highlights = yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: 3)
        #expect(yearHighlightsAfterSwap(highlights: highlights, index: 1, replacementAssetLocalIdentifier: "s10") == ["s90", "s10", "s50"])
        #expect(yearHighlightsAfterSwap(highlights: highlights, index: 3, replacementAssetLocalIdentifier: "s10") == ["s90", "s70", "s50"])
    }
}

/// 1 年のひとことを出す条件 (isYearCommentCurrent) のテスト
struct YearCommentConditionTests {
    /// 評価が起点から 0 秒後と 10 秒後に返った 2 枚の 12 選
    private let highlights = [
        evaluation(identifier: "first", score: 90, secondsAfterStart: 0),
        evaluation(identifier: "second", score: 80, secondsAfterStart: 10),
    ]

    /// 起点から requestedSecondsAfterStart 秒後に、assetLocalIdentifiers の 12 選について頼んだひとこと
    private func yearComment(assetLocalIdentifiers: [String], requestedSecondsAfterStart: TimeInterval) -> YearComment {
        YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: assetLocalIdentifiers, requestedAt: startOf2026.addingTimeInterval(requestedSecondsAfterStart))
    }

    /// 保存した並びが今の 12 選と同じで、評価がどれも頼んだ時刻より前なら出す
    @Test func showsWhenSameOrderAndEvaluatedBeforeRequest() {
        #expect(isYearCommentCurrent(yearComment: yearComment(assetLocalIdentifiers: ["first", "second"], requestedSecondsAfterStart: 11), highlights: highlights))
    }

    /// 並びが違えば (同じ写真で順が違っても) 出さない
    @Test func hidesWhenOrderDiffers() {
        #expect(!isYearCommentCurrent(yearComment: yearComment(assetLocalIdentifiers: ["second", "first"], requestedSecondsAfterStart: 11), highlights: highlights))
        #expect(!isYearCommentCurrent(yearComment: yearComment(assetLocalIdentifiers: ["first"], requestedSecondsAfterStart: 11), highlights: highlights))
    }

    /// 評価し直した後 (評価の時刻が頼んだ時刻より後) は出さない。頼んだ時刻と同じ時刻に返った評価も出さない
    @Test func hidesWhenEvaluatedAtOrAfterRequest() {
        #expect(!isYearCommentCurrent(yearComment: yearComment(assetLocalIdentifiers: ["first", "second"], requestedSecondsAfterStart: 5), highlights: highlights))
        #expect(!isYearCommentCurrent(yearComment: yearComment(assetLocalIdentifiers: ["first", "second"], requestedSecondsAfterStart: 10), highlights: highlights))
    }

    /// ひとことがまだ無い時は出さない
    @Test func hidesWithoutYearComment() {
        #expect(!isYearCommentCurrent(yearComment: nil, highlights: highlights))
    }
}
