import Foundation
import Testing
import Vision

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
    burstMergeIntervalSeconds: Int = RecapTuning.standard.burstMergeIntervalSeconds,
    contentScanPhotoLimit: Int = RecapTuning.standard.contentScanPhotoLimit,
    similarPhotoDistance: Double = RecapTuning.standard.similarPhotoDistance,
    excludesUtilityPhotos: Bool = RecapTuning.standard.excludesUtilityPhotos
) -> RecapTuning {
    var tuning = RecapTuning.standard
    tuning.candidateCount = candidateCount
    tuning.candidateLimitPerMonth = candidateLimitPerMonth
    tuning.prefersFavorites = prefersFavorites
    tuning.excludesScreenshots = excludesScreenshots
    tuning.burstMergeIntervalSeconds = burstMergeIntervalSeconds
    tuning.contentScanPhotoLimit = contentScanPhotoLimit
    tuning.similarPhotoDistance = similarPhotoDistance
    tuning.excludesUtilityPhotos = excludesUtilityPhotos
    return tuning
}

/// 2026 年の写真から、analyses (写真の識別子ごとの中身) を使って候補を選ぶ
private func select(
    photos: [LibraryPhoto],
    // [:]: 中身を見られなかった時の選び方 (撮影日時だけで選ぶ) を確かめるテストが多く、中身を使うテストだけが渡すため
    analyses: [String: PhotoContentAnalysis] = [:],
    tuning: RecapTuning
) -> [String] {
    selectCandidates(photos: photos, analyses: analyses, tuning: tuning, year: 2026, calendar: tokyoCalendar)
}

/// 写りの点 overallScore で、書類のような写真かが isUtility の、似た写真のまとまり group (featurePrint は group の位置だけが 1 の 4 要素。違うまとまりどうしの距離は √2) の中身。
/// isUtility の既定は false (ほとんどのテストは書類のような写真を外す決まりと関係が無く、外されない写真で選び方を確かめるため)
private func analysis(overallScore: Double, group: Int, isUtility: Bool = false) -> PhotoContentAnalysis {
    PhotoContentAnalysis(overallScore: overallScore, isUtility: isUtility, featurePrint: (0..<4).map { $0 == group ? 1 : 0 })
}

/// 候補を選ぶ処理 (selectCandidates(photos:analyses:tuning:year:calendar:)) のテスト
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
        let selected = select(photos: (0..<10).map { photo(identifier: "march\($0)", date: date(month: 3, hour: $0)) } + [photo(identifier: "april", date: date(month: 4))], tuning: tuning(candidateLimitPerMonth: 3))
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

/// 写真の中身 (写りの点と似ている度合い) を使って候補を選ぶ処理のテスト
struct ContentBasedCandidateSelectionTests {
    /// 中身を見た写真が 0 枚なら空、1 枚ならその 1 枚を返す (書類のような写真を外す時は、その 1 枚が書類のようなら空)
    @Test func returnsNothingOrTheOnlyPhoto() {
        #expect(select(photos: [], analyses: ["p0": analysis(overallScore: 0.5, group: 0)], tuning: tuning()).isEmpty)
        #expect(select(photos: [photo(identifier: "p0", date: date(month: 6))], analyses: ["p0": analysis(overallScore: -0.9, group: 0)], tuning: tuning()) == ["p0"])
        #expect(
            select(
                photos: [photo(identifier: "p0", date: date(month: 6))],
                analyses: ["p0": analysis(overallScore: 0.9, group: 0, isUtility: true)],
                tuning: tuning(excludesUtilityPhotos: true)
            ).isEmpty
        )
    }

    /// 似た写真のまとまりからは写りの点の最も高い 1 枚だけを取り、点の高い順に月の上限まで取る
    @Test func picksBestPhotoOfEachSimilarGroup() {
        #expect(
            select(
                photos: (0..<6).map { photo(identifier: "p\($0)", date: date(month: 5, day: $0 + 1)) },
                analyses: [
                    "p0": analysis(overallScore: 0.1, group: 0),
                    "p1": analysis(overallScore: 0.9, group: 0),
                    "p2": analysis(overallScore: 0.5, group: 1),
                    "p3": analysis(overallScore: 0.4, group: 1),
                    "p4": analysis(overallScore: 0.3, group: 2),
                    "p5": analysis(overallScore: 0.2, group: 3),
                ],
                tuning: tuning(candidateLimitPerMonth: 3, burstMergeIntervalSeconds: 0)
            ) == ["p1", "p2", "p4"]
        )
    }

    /// 中身を見た写真で月の上限に届かない時は、中身を見ていない写真から等間隔に足して上限まで埋める。似た写真・書類のような写真として外した写真では埋めない
    @Test func fillsMonthWithUnanalyzedPhotosButNotWithExcludedOnes() {
        #expect(
            select(
                photos: (0..<6).map { photo(identifier: "p\($0)", date: date(month: 5, day: $0 + 1)) },
                analyses: [
                    "p0": analysis(overallScore: 0.9, group: 0),
                    "p1": analysis(overallScore: 0.8, group: 0),
                    "p2": analysis(overallScore: 0.7, group: 1, isUtility: true),
                ],
                tuning: tuning(candidateLimitPerMonth: 3, burstMergeIntervalSeconds: 0, excludesUtilityPhotos: true)
            ) == ["p0", "p3", "p5"]
        )
        #expect(
            select(
                photos: (0..<6).map { photo(identifier: "p\($0)", date: date(month: 5, day: $0 + 1)) },
                analyses: ["p0": analysis(overallScore: 0.9, group: 0)],
                tuning: tuning(candidateLimitPerMonth: 1, burstMergeIntervalSeconds: 0)
            ) == ["p0"]
        )
    }

    /// 近さがちょうど似た写真とみなす近さの写真は、似ていない写真として取る (未満だけが似た写真)
    @Test func distanceEqualToThresholdIsNotSimilar() {
        let photos = (0..<2).map { photo(identifier: "p\($0)", date: date(month: 5, day: $0 + 1)) }
        let analyses = [
            "p0": PhotoContentAnalysis(overallScore: 0.9, isUtility: false, featurePrint: [0, 0]),
            "p1": PhotoContentAnalysis(overallScore: 0.5, isUtility: false, featurePrint: [0.5, 0]),
        ]
        #expect(select(photos: photos, analyses: analyses, tuning: tuning(burstMergeIntervalSeconds: 0, similarPhotoDistance: 0.5)) == ["p0", "p1"])
        #expect(select(photos: photos, analyses: analyses, tuning: tuning(burstMergeIntervalSeconds: 0, similarPhotoDistance: 0.51)) == ["p0"])
    }

    /// 書類のような写真は excludesUtilityPhotos が true の時だけ外す
    @Test func excludesUtilityPhotosOnlyWhenEnabled() {
        let photos = (0..<2).map { photo(identifier: "p\($0)", date: date(month: 5, day: $0 + 1)) }
        let analyses = ["p0": analysis(overallScore: 0.9, group: 0, isUtility: true), "p1": analysis(overallScore: 0.1, group: 1)]
        #expect(select(photos: photos, analyses: analyses, tuning: tuning(burstMergeIntervalSeconds: 0, excludesUtilityPhotos: true)) == ["p1"])
        #expect(select(photos: photos, analyses: analyses, tuning: tuning(burstMergeIntervalSeconds: 0, excludesUtilityPhotos: false)) == ["p0", "p1"])
    }

    /// prefersFavorites が true なら、写りの点が低くてもお気に入りを先に取る
    @Test func favoritesComeBeforeHigherScores() {
        let photos = [
            photo(identifier: "plain", date: date(month: 5, day: 1)),
            photo(identifier: "favorite", date: date(month: 5, day: 2), isFavorite: true),
        ]
        let analyses = ["plain": analysis(overallScore: 0.9, group: 0), "favorite": analysis(overallScore: -0.5, group: 1)]
        for (prefersFavorites, expected) in [(true, ["favorite"]), (false, ["plain"])] {
            #expect(select(photos: photos, analyses: analyses, tuning: tuning(candidateLimitPerMonth: 1, prefersFavorites: prefersFavorites)) == expected)
        }
    }

    /// 中身を見た写真が無い月は撮影日時で等間隔に選び、中身を見た写真で上限に届かない月は中身を見ていない写真から等間隔に足して埋める
    @Test func monthsWithoutAnalysesFallBackToEvenSpacing() {
        let june = (0..<4).map { photo(identifier: "june\($0)", date: date(month: 6, day: $0 + 1)) }
        let selected = select(
            photos: (0..<4).map { photo(identifier: "may\($0)", date: date(month: 5, day: $0 + 1)) } + june,
            analyses: ["may3": analysis(overallScore: 0.1, group: 0)],
            tuning: tuning(candidateLimitPerMonth: 2, burstMergeIntervalSeconds: 0)
        )
        // 5 月: 中身を見た may3 と、中身を見ていない may0〜may2 の真ん中の may1。6 月: 中身を見た写真が無いので 6 月だけで選んだ時と同じ
        #expect(selected == ["may1", "may3"] + select(photos: june, tuning: tuning(candidateLimitPerMonth: 2, burstMergeIntervalSeconds: 0)))
        #expect(selected.count == 4)
    }

    /// 全体の上限で切る時は各月の 1 枚目を先に残す (中身で選んだ月でも同じ)
    @Test func overallLimitKeepsFirstOfEachMonth() {
        #expect(
            select(
                photos: [5, 6].flatMap { month in (0..<2).map { photo(identifier: "m\(month)-\($0)", date: date(month: month, day: $0 + 1)) } },
                analyses: [
                    "m5-0": analysis(overallScore: 0.2, group: 0), "m5-1": analysis(overallScore: 0.8, group: 1),
                    "m6-0": analysis(overallScore: 0.7, group: 0), "m6-1": analysis(overallScore: 0.1, group: 1),
                ],
                tuning: tuning(candidateCount: 2, candidateLimitPerMonth: 2, burstMergeIntervalSeconds: 0)
            ) == ["m5-1", "m6-0"]
        )
    }

    /// 同じ入力には、photos の並び順によらず同じ候補を返す
    @Test func isDeterministicWithAnalyses() {
        let photos = (0..<8).map { photo(identifier: "p\($0)", date: date(month: 3 + $0 % 2, day: $0 + 1)) }
        let analyses = Dictionary(uniqueKeysWithValues: photos.enumerated().map { ($0.element.localIdentifier, analysis(overallScore: Double($0.offset % 3), group: $0.offset % 4)) })
        let settings = tuning(candidateLimitPerMonth: 2, burstMergeIntervalSeconds: 0)
        #expect(select(photos: photos.reversed(), analyses: analyses, tuning: settings) == select(photos: photos, analyses: analyses, tuning: settings))
    }
}

/// 中身を見る写真を撮影日時の情報で絞る処理 (contentScanPhotoAssetLocalIdentifiers) のテスト
struct ContentScanPhotoSelectionTests {
    /// 上限を月に順に割り当て、写真の少ない月の空きはほかの月に回す。スクリーンショットと年の外の写真は含めない
    @Test func spreadsLimitAcrossMonths() {
        let identifiers = contentScanPhotoAssetLocalIdentifiers(
            photos: (0..<10).map { photo(identifier: "jan\($0)", date: date(month: 1, day: $0 + 1)) }
                + [photo(identifier: "feb0", date: date(month: 2))]
                + [photo(identifier: "shot", date: date(month: 3), isScreenshot: true)]
                + [photo(identifier: "lastYear", date: date(year: 2025, month: 5))],
            tuning: tuning(burstMergeIntervalSeconds: 0, contentScanPhotoLimit: 5), year: 2026, calendar: tokyoCalendar)
        #expect(identifiers.count == 5)
        #expect(identifiers.contains("feb0"))
        #expect(identifiers.filter { $0.hasPrefix("jan") }.count == 4)
        #expect(!identifiers.contains("shot"))
        #expect(!identifiers.contains("lastYear"))
    }

    /// 写真が上限より少なければ全部、上限が 0 以下なら空
    @Test func returnsAllOrNothingAtBounds() {
        let photos = (0..<3).map { photo(identifier: "p\($0)", date: date(month: 4, day: $0 + 1)) }
        #expect(contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning(burstMergeIntervalSeconds: 0, contentScanPhotoLimit: 10), year: 2026, calendar: tokyoCalendar) == ["p0", "p1", "p2"])
        #expect(contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning(contentScanPhotoLimit: 0), year: 2026, calendar: tokyoCalendar).isEmpty)
        #expect(contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning(contentScanPhotoLimit: -1), year: 2026, calendar: tokyoCalendar).isEmpty)
    }

    /// prefersFavorites が true なら、月の中でお気に入りを先に選ぶ
    @Test func prefersFavoritesWithinMonth() {
        let photos = (0..<6).map { photo(identifier: "p\($0)", date: date(month: 4, day: $0 + 1), isFavorite: $0 == 5) }
        #expect(
            contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning(prefersFavorites: true, burstMergeIntervalSeconds: 0, contentScanPhotoLimit: 1), year: 2026, calendar: tokyoCalendar) == ["p5"]
        )
        #expect(
            contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning(prefersFavorites: false, burstMergeIntervalSeconds: 0, contentScanPhotoLimit: 1), year: 2026, calendar: tokyoCalendar) != ["p5"]
        )
    }
}

/// 画像の特徴の数値の近さ (featurePrintDistance) と、Vision の数値の読み出し (featurePrintValues) のテスト
struct FeaturePrintTests {
    /// 同じ数値は 0、違う数値はユークリッド距離、要素の数が違う時と空 (Vision の数値を読めなかった) の時は無限大 (似た写真としてまとめない)
    @Test func distanceIsEuclidean() {
        #expect(featurePrintDistance(first: [1, 2], second: [1, 2]) == 0)
        #expect(featurePrintDistance(first: [0, 0], second: [3, 4]) == 5)
        #expect(featurePrintDistance(first: [0], second: [0, 0]) == .infinity)
        #expect(featurePrintDistance(first: [], second: []) == .infinity)
        #expect(featurePrintDistance(first: [], second: [0]) == .infinity)
        #expect(featurePrintDistance(first: [0], second: [0]) == 0)
    }

    /// Float と Double の並びを読み、要素の大きさで割り切れない余りは読まない
    @Test func readsFloatAndDoubleData() {
        let floats: [Float] = [1.5, -2]
        #expect(featurePrintValues(data: floats.withUnsafeBytes { Data($0) }, elementType: .float) == [1.5, -2])
        #expect(featurePrintValues(data: ([0.25, 4] as [Double]).withUnsafeBytes { Data($0) }, elementType: .double) == [0.25, 4])
        #expect(featurePrintValues(data: floats.withUnsafeBytes { Data($0) } + Data([1]), elementType: .float) == [1.5, -2])
    }
}

/// 月ごとの割り当て (monthlyQuotas(photoCountsByMonth:limit:)) のテスト
struct MonthlyQuotasTests {
    /// 12 か月に 1 枚ずつ順に割り当てる。写真の少ない月を割り当てきったら、残りを写真の多い月に回す
    @Test func assignsOneByOneAndPassesLeftoverToOtherMonths() {
        #expect(monthlyQuotas(photoCountsByMonth: [1: 5, 2: 1, 12: 2], limit: 6) == [1: 3, 2: 1, 12: 2])
    }

    /// 上限が写真の合計以上なら、どの月も写真の枚数どおり (写真の枚数を超えない)
    @Test(arguments: [8, 9, 100])
    func neverExceedsPhotoCountOfMonth(limit: Int) {
        #expect(monthlyQuotas(photoCountsByMonth: [3: 5, 7: 3], limit: limit) == [3: 5, 7: 3])
    }

    /// 上限が 1 なら最初の写真のある月だけに 1 枚
    @Test func limitOneGoesToFirstMonthWithPhotos() {
        #expect(monthlyQuotas(photoCountsByMonth: [4: 2, 9: 2], limit: 1) == [4: 1])
    }

    /// 上限が 0 以下の時と写真が無い時は空
    @Test(arguments: [([3: 5], 0), ([3: 5], -1), ([:], 5)] as [([Int: Int], Int)])
    func returnsNothingWithoutLimitOrPhotos(photoCountsByMonth: [Int: Int], limit: Int) {
        #expect(monthlyQuotas(photoCountsByMonth: photoCountsByMonth, limit: limit).isEmpty)
    }
}
