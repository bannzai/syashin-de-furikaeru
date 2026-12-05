import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// tokyoCalendar で数えた year 年 month 月 day 日 hour 時 minute 分 second 秒。
/// year の既定 2026 は、テストが候補を選ぶ年 (select の year) に合わせた。
/// day 1・hour 12 (正午)・minute 0・second 0 は、どの時間帯で数えても日付と年の境目をまたがない時刻にするため
private func date(year: Int = 2026, month: Int, day: Int = 1, hour: Int = 12, minute: Int = 0, second: Int = 0) -> Date {
    tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
}

/// identifier の写真の情報を作る
private func photo(identifier: String, date: Date, isFavorite: Bool = false, isScreenshot: Bool = false) -> LibraryPhoto {
    LibraryPhoto(localIdentifier: identifier, creationDate: date, isFavorite: isFavorite, isScreenshot: isScreenshot)
}

/// 調整する値の既定から、候補を選ぶ処理に効く値だけを変えたもの
private func tuning(
    candidateCount: Int = RecapTuning.standard.candidateCount,
    candidateLimitPerMonth: Int = RecapTuning.standard.candidateLimitPerMonth,
    prefersFavorites: Bool = RecapTuning.standard.prefersFavorites,
    excludesScreenshots: Bool = RecapTuning.standard.excludesScreenshots,
    burstMergeIntervalSeconds: Int = RecapTuning.standard.burstMergeIntervalSeconds
) -> RecapTuning {
    var tuning = RecapTuning.standard
    tuning.candidateCount = candidateCount
    tuning.candidateLimitPerMonth = candidateLimitPerMonth
    tuning.prefersFavorites = prefersFavorites
    tuning.excludesScreenshots = excludesScreenshots
    tuning.burstMergeIntervalSeconds = burstMergeIntervalSeconds
    return tuning
}

/// 2026 年の写真から候補を選ぶ
private func select(photos: [LibraryPhoto], tuning: RecapTuning) -> [String] {
    selectCandidates(photos: photos, tuning: tuning, year: 2026, calendar: tokyoCalendar)
}

/// 候補を選ぶ処理 (selectCandidates(photos:tuning:year:calendar:)) のテスト
struct CandidateSelectionTests {
    /// 写真が無い時は空の一覧を返す
    @Test func returnsEmptyForNoPhotos() {
        #expect(select(photos: [], tuning: tuning()).isEmpty)
    }

    /// excludesScreenshots が true の時だけスクリーンショットを外す
    @Test func excludesScreenshotsOnlyWhenTuningSaysSo() {
        let photos = [
            photo(identifier: "camera", date: date(month: 3, hour: 10)),
            photo(identifier: "screenshot", date: date(month: 3, hour: 11), isScreenshot: true),
        ]
        #expect(select(photos: photos, tuning: tuning(excludesScreenshots: true)) == ["camera"])
        #expect(select(photos: photos, tuning: tuning(excludesScreenshots: false)) == ["camera", "screenshot"])
    }

    /// 間隔の秒数未満に撮った写真を 1 枚にまとめる
    @Test func mergesPhotosTakenWithinInterval() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, second: 0)),
                    photo(identifier: "retake", date: date(month: 3, second: 59)),
                ], tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first"])
    }

    /// ちょうど間隔の秒数だけ離れた写真はまとめない
    @Test func keepsPhotosExactlyIntervalApart() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, minute: 0)),
                    photo(identifier: "next", date: date(month: 3, minute: 1)),
                ], tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first", "next"])
    }

    /// burstMergeIntervalSeconds を変えると結果が変わる
    @Test func burstIntervalChangesResult() {
        let photos = [
            photo(identifier: "first", date: date(month: 3, minute: 0)),
            photo(identifier: "twoMinutesLater", date: date(month: 3, minute: 2)),
        ]
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first", "twoMinutesLater"])
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 180)) == ["first"])
    }

    /// まとまりの間隔は、前の写真からではなくまとまりの最初の写真から測る
    @Test func measuresBurstFromFirstPhotoOfGroup() {
        // 40 秒おきに 3 枚。3 枚目は 1 枚目から 80 秒後のため、間隔 60 秒では別のまとまりになる
        #expect(
            select(
                photos: [
                    photo(identifier: "a", date: date(month: 3, second: 0)),
                    photo(identifier: "b", date: date(month: 3, second: 40)),
                    photo(identifier: "c", date: date(month: 3, minute: 1, second: 20)),
                ], tuning: tuning(burstMergeIntervalSeconds: 60)) == ["a", "c"])
    }

    /// 間隔が 0 以下の時はまとめない
    @Test func doesNotMergeWhenIntervalIsNotPositive() {
        let photos = [
            photo(identifier: "first", date: date(month: 3, second: 0)),
            photo(identifier: "second", date: date(month: 3, second: 1)),
        ]
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 0)) == ["first", "second"])
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: -5)) == ["first", "second"])
    }

    /// prefersFavorites が false でも、まとめた中のお気に入りを残す
    @Test func keepsFavoriteInMergedBurstEvenWithoutPreferringFavorites() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, second: 0)),
                    photo(identifier: "favorite", date: date(month: 3, second: 10), isFavorite: true),
                    photo(identifier: "third", date: date(month: 3, second: 20)),
                ], tuning: tuning(prefersFavorites: false)) == ["favorite"])
    }

    /// 1 か月から選ぶ枚数が candidateLimitPerMonth を超えない
    @Test func doesNotExceedLimitPerMonth() {
        // 3 月に 1 時間おきの 10 枚と、4 月に 1 枚
        let march = (0..<10).map { photo(identifier: "march\($0)", date: date(month: 3, hour: $0)) }
        let selected = select(photos: march + [photo(identifier: "april", date: date(month: 4))], tuning: tuning(candidateLimitPerMonth: 3))
        #expect(selected.filter { $0.hasPrefix("march") }.count == 3)
        #expect(selected.contains("april"))
    }

    /// candidateLimitPerMonth を変えると結果が変わる
    @Test func limitPerMonthChangesResult() {
        let march = (0..<10).map { photo(identifier: "march\($0)", date: date(month: 3, hour: $0)) }
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2)).count == 2)
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 4)).count == 4)
    }

    /// 月の上限より写真が多い時は、月の中で等間隔に選ぶ
    @Test func spreadsPicksAcrossMonth() {
        // 6 枚から 2 枚を選ぶ時は、前半と後半の真ん中 (2 枚目と 5 枚目) を取る
        #expect(select(photos: (0..<6).map { photo(identifier: "march\($0)", date: date(month: 3, day: $0 + 1)) }, tuning: tuning(candidateLimitPerMonth: 2)) == ["march1", "march4"])
    }

    /// 写真が少ない月の空きをほかの月に回さない
    @Test func doesNotMoveEmptySlotsToOtherMonths() {
        // 1 月は 1 枚だけ。空いた 2 枠を 2 月に回さないため、全体は 4 枚になる
        #expect(select(photos: [photo(identifier: "january", date: date(month: 1))] + (0..<10).map { photo(identifier: "february\($0)", date: date(month: 2, hour: $0)) }, tuning: tuning(candidateCount: 10, candidateLimitPerMonth: 3)).count == 4)
    }

    /// 全体で candidateCount を超えず、各月の 1 枚目から順に取る
    @Test func doesNotExceedCandidateCountAndTrimsEvenlyAcrossMonths() {
        // 3 か月に 3 枚ずつ。全体 4 枚なら、各月の 1 枚目 (3 枚) と、早い月の 2 枚目 (1 枚) を取る
        #expect(
            select(
                photos: [1, 2, 3].flatMap { month in
                    (0..<3).map { photo(identifier: "m\(month)-\($0)", date: date(month: month, hour: $0)) }
                }, tuning: tuning(candidateCount: 4, candidateLimitPerMonth: 3)) == ["m1-0", "m1-1", "m2-0", "m3-0"])
    }

    /// candidateCount を変えると結果が変わる
    @Test func candidateCountChangesResult() {
        let photos = (1...12).map { photo(identifier: "month\($0)", date: date(month: $0)) }
        #expect(select(photos: photos, tuning: tuning(candidateCount: 12)).count == 12)
        #expect(select(photos: photos, tuning: tuning(candidateCount: 5)) == ["month1", "month2", "month3", "month4", "month5"])
    }

    /// prefersFavorites が true の時は月の中でお気に入りを先に選ぶ
    @Test func prefersFavoritesWithinMonth() {
        // 5 枚 (別々の日) から 2 枚。お気に入りは 5 枚目
        let march = (0..<5).map { photo(identifier: "march\($0)", date: date(month: 3, day: $0 + 1), isFavorite: $0 == 4) }
        // 優先する: お気に入り 1 枚と、残り 4 枚の真ん中 (3 枚目)
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2, prefersFavorites: true)) == ["march2", "march4"])
        // 優先しない: 5 枚から等間隔に 2 枚目と 4 枚目
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2, prefersFavorites: false)) == ["march1", "march3"])
    }

    /// prefersFavorites が true の時は全体の枚数で切る時にもお気に入りを先に取る
    @Test func prefersFavoritesWhenTrimmingToCandidateCount() {
        let photos = [
            photo(identifier: "january", date: date(month: 1)),
            photo(identifier: "februaryFavorite", date: date(month: 2), isFavorite: true),
        ]
        #expect(select(photos: photos, tuning: tuning(candidateCount: 1, prefersFavorites: true)) == ["februaryFavorite"])
        #expect(select(photos: photos, tuning: tuning(candidateCount: 1, prefersFavorites: false)) == ["january"])
    }

    /// 振り返る年の最初と最後の瞬間の写真を残し、前後の年の写真を外す
    @Test func excludesPhotosOutsideYear() {
        #expect(
            select(
                photos: [
                    photo(identifier: "lastYear", date: date(year: 2025, month: 12, day: 31, hour: 23, minute: 59, second: 59)),
                    photo(identifier: "firstMoment", date: date(year: 2026, month: 1, day: 1, hour: 0)),
                    photo(identifier: "lastMoment", date: date(year: 2026, month: 12, day: 31, hour: 23, minute: 59, second: 59)),
                    photo(identifier: "nextYear", date: date(year: 2027, month: 1, day: 1, hour: 0)),
                ], tuning: tuning()) == ["firstMoment", "lastMoment"])
    }

    /// 年の境目を、渡した Calendar の時間帯で数える
    @Test func countsYearInGivenCalendarTimeZone() {
        // UTC では 2025-12-31 15:30 だが、日本時間では 2026-01-01 00:30
        #expect(select(photos: [photo(identifier: "newYearInTokyo", date: Date(timeIntervalSince1970: 1_767_195_000))], tuning: tuning()) == ["newYearInTokyo"])
    }

    /// 入力の並び順によらず同じ結果を返す
    @Test func returnsSameResultRegardlessOfInputOrder() {
        let photos = [1, 2, 3].flatMap { month in
            (0..<8).map { index in
                photo(identifier: "m\(month)-\(index)", date: date(month: month, day: index + 1), isFavorite: index % 3 == 0, isScreenshot: index == 5)
            }
        }
        let settings = tuning(candidateCount: 7, candidateLimitPerMonth: 3, burstMergeIntervalSeconds: 0)
        let expected = select(photos: photos, tuning: settings)
        #expect(expected.count == 7)
        #expect(select(photos: Array(photos.reversed()), tuning: settings) == expected)
        #expect(select(photos: Array(photos[10...] + photos[..<10]), tuning: settings) == expected)
    }

    /// 撮影日時が同じ写真は識別子の順で扱う
    @Test func breaksSameTimeTieByIdentifier() {
        // 撮影日時が同じ 2 枚は識別子の順で並べるため、まとめた時に残るのは入力の順によらず識別子が先の方
        let photos = [
            photo(identifier: "sameTimeB", date: date(month: 4)),
            photo(identifier: "sameTimeA", date: date(month: 4)),
        ]
        #expect(select(photos: photos, tuning: tuning()) == ["sameTimeA"])
        #expect(select(photos: Array(photos.reversed()), tuning: tuning()) == ["sameTimeA"])
    }

    /// 枚数の値が 0 以下の時は空の一覧を返す
    @Test func returnsEmptyForNonPositiveCounts() {
        let photos = [photo(identifier: "only", date: date(month: 3))]
        #expect(select(photos: photos, tuning: tuning(candidateCount: 0)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateCount: -1)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateLimitPerMonth: 0)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateLimitPerMonth: -1)).isEmpty)
    }
}
