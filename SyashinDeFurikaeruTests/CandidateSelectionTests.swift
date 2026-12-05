import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// tokyoCalendar で数えた year 年 month 月 day 日 hour 時 minute 分 second 秒
private func date(year: Int = 2026, month: Int, day: Int = 1, hour: Int = 12, minute: Int = 0, second: Int = 0) -> Date {
    tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
}

/// identifier の写真の情報を作る
private func photo(identifier: String, date: Date, isFavorite: Bool = false, isScreenshot: Bool = false) -> LibraryPhoto {
    LibraryPhoto(localIdentifier: identifier, creationDate: date, isFavorite: isFavorite, isScreenshot: isScreenshot)
}

/// 調整する値の既定から、候補を選ぶ処理に効く値だけを変えたもの
private func tuning(
    candidateCount: Int = 50,
    candidateLimitPerMonth: Int = 5,
    prefersFavorites: Bool = true,
    excludesScreenshots: Bool = true,
    burstMergeIntervalSeconds: Int = 60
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
    @Test func returnsEmptyForNoPhotos() {
        #expect(select(photos: [], tuning: tuning()).isEmpty)
    }

    @Test func excludesScreenshotsOnlyWhenTuningSaysSo() {
        let photos = [
            photo(identifier: "camera", date: date(month: 3, hour: 10)),
            photo(identifier: "screenshot", date: date(month: 3, hour: 11), isScreenshot: true),
        ]
        #expect(select(photos: photos, tuning: tuning(excludesScreenshots: true)) == ["camera"])
        #expect(select(photos: photos, tuning: tuning(excludesScreenshots: false)) == ["camera", "screenshot"])
    }

    @Test func mergesPhotosTakenWithinInterval() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, second: 0)),
                    photo(identifier: "retake", date: date(month: 3, second: 59)),
                ], tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first"])
    }

    @Test func keepsPhotosExactlyIntervalApart() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, minute: 0)),
                    photo(identifier: "next", date: date(month: 3, minute: 1)),
                ], tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first", "next"])
    }

    @Test func burstIntervalChangesResult() {
        let photos = [
            photo(identifier: "first", date: date(month: 3, minute: 0)),
            photo(identifier: "twoMinutesLater", date: date(month: 3, minute: 2)),
        ]
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 60)) == ["first", "twoMinutesLater"])
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 180)) == ["first"])
    }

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

    @Test func doesNotMergeWhenIntervalIsNotPositive() {
        let photos = [
            photo(identifier: "first", date: date(month: 3, second: 0)),
            photo(identifier: "second", date: date(month: 3, second: 1)),
        ]
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 0)) == ["first", "second"])
        #expect(select(photos: photos, tuning: tuning(burstMergeIntervalSeconds: -5)) == ["first", "second"])
    }

    @Test func keepsFavoriteInMergedBurstEvenWithoutPreferringFavorites() {
        #expect(
            select(
                photos: [
                    photo(identifier: "first", date: date(month: 3, second: 0)),
                    photo(identifier: "favorite", date: date(month: 3, second: 10), isFavorite: true),
                    photo(identifier: "third", date: date(month: 3, second: 20)),
                ], tuning: tuning(prefersFavorites: false)) == ["favorite"])
    }

    @Test func doesNotExceedLimitPerMonth() {
        // 3 月に 1 時間おきの 10 枚と、4 月に 1 枚
        let march = (0..<10).map { photo(identifier: "march\($0)", date: date(month: 3, hour: $0)) }
        let selected = select(photos: march + [photo(identifier: "april", date: date(month: 4))], tuning: tuning(candidateLimitPerMonth: 3))
        #expect(selected.filter { $0.hasPrefix("march") }.count == 3)
        #expect(selected.contains("april"))
    }

    @Test func limitPerMonthChangesResult() {
        let march = (0..<10).map { photo(identifier: "march\($0)", date: date(month: 3, hour: $0)) }
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2)).count == 2)
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 4)).count == 4)
    }

    @Test func spreadsPicksAcrossMonth() {
        // 6 枚から 2 枚を選ぶ時は、前半と後半の真ん中 (2 枚目と 5 枚目) を取る
        let march = (0..<6).map { photo(identifier: "march\($0)", date: date(month: 3, day: $0 + 1)) }
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2)) == ["march1", "march4"])
    }

    @Test func doesNotMoveEmptySlotsToOtherMonths() {
        // 1 月は 1 枚だけ。空いた 2 枠を 2 月に回さないため、全体は 4 枚になる
        let february = (0..<10).map { photo(identifier: "february\($0)", date: date(month: 2, hour: $0)) }
        #expect(select(photos: [photo(identifier: "january", date: date(month: 1))] + february, tuning: tuning(candidateCount: 10, candidateLimitPerMonth: 3)).count == 4)
    }

    @Test func doesNotExceedCandidateCountAndTrimsEvenlyAcrossMonths() {
        // 3 か月に 3 枚ずつ。全体 4 枚なら、各月の 1 枚目 (3 枚) と、早い月の 2 枚目 (1 枚) を取る
        #expect(
            select(
                photos: [1, 2, 3].flatMap { month in
                    (0..<3).map { photo(identifier: "m\(month)-\($0)", date: date(month: month, hour: $0)) }
                }, tuning: tuning(candidateCount: 4, candidateLimitPerMonth: 3)) == ["m1-0", "m1-1", "m2-0", "m3-0"])
    }

    @Test func candidateCountChangesResult() {
        let photos = (1...12).map { photo(identifier: "month\($0)", date: date(month: $0)) }
        #expect(select(photos: photos, tuning: tuning(candidateCount: 12)).count == 12)
        #expect(select(photos: photos, tuning: tuning(candidateCount: 5)) == ["month1", "month2", "month3", "month4", "month5"])
    }

    @Test func prefersFavoritesWithinMonth() {
        // 5 枚 (別々の日) から 2 枚。お気に入りは 5 枚目
        let march = (0..<5).map { photo(identifier: "march\($0)", date: date(month: 3, day: $0 + 1), isFavorite: $0 == 4) }
        // 優先する: お気に入り 1 枚と、残り 4 枚の真ん中 (3 枚目)
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2, prefersFavorites: true)) == ["march2", "march4"])
        // 優先しない: 5 枚から等間隔に 2 枚目と 4 枚目
        #expect(select(photos: march, tuning: tuning(candidateLimitPerMonth: 2, prefersFavorites: false)) == ["march1", "march3"])
    }

    @Test func prefersFavoritesWhenTrimmingToCandidateCount() {
        let photos = [
            photo(identifier: "january", date: date(month: 1)),
            photo(identifier: "februaryFavorite", date: date(month: 2), isFavorite: true),
        ]
        #expect(select(photos: photos, tuning: tuning(candidateCount: 1, prefersFavorites: true)) == ["februaryFavorite"])
        #expect(select(photos: photos, tuning: tuning(candidateCount: 1, prefersFavorites: false)) == ["january"])
    }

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

    @Test func countsYearInGivenCalendarTimeZone() {
        // UTC では 2025-12-31 15:30 だが、日本時間では 2026-01-01 00:30
        #expect(select(photos: [photo(identifier: "newYearInTokyo", date: Date(timeIntervalSince1970: 1_767_195_000))], tuning: tuning()) == ["newYearInTokyo"])
    }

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

    @Test func breaksSameTimeTieByIdentifier() {
        // 撮影日時が同じ 2 枚は識別子の順で並べるため、まとめた時に残るのは入力の順によらず識別子が先の方
        let photos = [
            photo(identifier: "sameTimeB", date: date(month: 4)),
            photo(identifier: "sameTimeA", date: date(month: 4)),
        ]
        #expect(select(photos: photos, tuning: tuning()) == ["sameTimeA"])
        #expect(select(photos: Array(photos.reversed()), tuning: tuning()) == ["sameTimeA"])
    }

    @Test func returnsEmptyForNonPositiveCounts() {
        let photos = [photo(identifier: "only", date: date(month: 3))]
        #expect(select(photos: photos, tuning: tuning(candidateCount: 0)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateCount: -1)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateLimitPerMonth: 0)).isEmpty)
        #expect(select(photos: photos, tuning: tuning(candidateLimitPerMonth: -1)).isEmpty)
    }
}
