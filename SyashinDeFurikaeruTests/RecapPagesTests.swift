import Foundation
import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// 振り返りのページの並びを作る処理と、ページに描く写真を読む処理 (recapPages・recapPhotoAssetLocalIdentifiers・loadRecapPhotoImages・loadRecapSwapChoiceImage) のテスト
struct RecapPagesTests {
    /// 1 月に 2 枚、3 月に 1 枚撮った写真
    private let photos = [(1, 10), (1, 20), (3, 10)].map { (month: Int, day: Int) in
        LibraryPhoto(
            localIdentifier: "photo-\(month)-\(day)",
            creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!,
            isFavorite: false,
            isScreenshot: false
        )
    }

    /// photos の識別子 identifier の写真に score の点数を付けた評価。評価が返った時刻は .distantPast
    private func evaluation(identifier: String, score: Int) -> PhotoEvaluation {
        PhotoEvaluation(
            assetLocalIdentifier: identifier,
            score: score,
            awardTitle: "賞",
            comment: "講評",
            evaluatedAt: .distantPast,
            capturedAt: photos.first { $0.localIdentifier == identifier }?.creationDate ?? .distantPast
        )
    }

    /// yearEvaluations・unavailableReason・places (既定は地名が 1 つも得られなかった時の空)・placesMap (既定は陸地の形を読めなかった時の nil)・people (既定は束ねた人がいなかった時の空)・
    /// keepsPeoplePage (既定は顔を調べ終えてから開いた時の false) でページを作る
    private func pages(
        yearEvaluations: YearEvaluations,
        unavailableReason: RecapUnavailableReason?,
        places: [RecapPlace] = [],
        placesMap: RecapPlacesMap? = nil,
        people: [RecapPerson]? = [],
        keepsPeoplePage: Bool = false
    ) -> [any RecapPage] {
        recapPages(
            year: 2026,
            photos: photos,
            calendar: tokyoCalendar,
            yearEvaluations: yearEvaluations,
            unavailableReason: unavailableReason,
            photoImages: [:],
            places: places,
            placesMap: placesMap,
            people: people,
            keepsPeoplePage: keepsPeoplePage,
            tuning: .standard
        )
    }

    /// 地名が得られた時は、ページ 2 の次に行った場所のページが出て、得られた地名だけが並ぶ
    @Test func placesPageFollowsMonthlyCountPage() throws {
        let places = [RecapPlace(month: 1, name: "鎌倉市"), RecapPlace(month: 3, name: "金沢市")]
        let result = pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]), unavailableReason: nil, places: places)
        #expect(result[1] is MonthlyPhotoCountPage)
        #expect(try #require(result[2] as? PlacesPage).places == places)
        #expect(try #require(result[2] as? PlacesPage).map == nil)
        #expect(result[3] is MonthlyHighlightPage)
    }

    /// 地図がある時は、行った場所のページにその地図が渡る。地図が無い時 (陸地の形を読めなかった時) も、地名があればページは出る (上の placesPageFollowsMonthlyCountPage)
    @Test func placesPageCarriesMap() throws {
        let map = RecapPlacesMap(frames: [RecapMapFrame(rect: CGRect(x: 0, y: 0, width: 1, height: 1), region: RecapMapRegion(west: 139, east: 140, south: 35, north: 36), land: Path(), marks: [])])
        #expect(
            try #require(
                pages(
                    yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]),
                    unavailableReason: nil,
                    places: [RecapPlace(month: 1, name: "鎌倉市")],
                    placesMap: map
                )[2] as? PlacesPage
            ).map == map
        )
    }

    /// 地名が 1 つも無い時は、地図があっても行った場所のページを出さない (見出しの数が 0 のページになるため)
    @Test func placesPageIsSkippedWithoutPlacesEvenWithMap() {
        #expect(
            !pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]), unavailableReason: nil, places: [], placesMap: RecapPlacesMap(frames: []))
                .contains { $0 is PlacesPage }
        )
    }

    /// 地名が 1 つも得られなかった時は、行った場所のページを出さない
    @Test func noPlacesPageWithoutPlaces() {
        #expect(!pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: nil).contains { $0 is PlacesPage })
    }

    /// 行った場所のページは PCC を使わないため、PCC を使えなかった時も理由のページの前に出す
    @Test func placesPageIsShownEvenWhenPCCIsUnavailable() throws {
        let result = pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: .networkFailure, places: [RecapPlace(month: 8, name: "台北市")])
        #expect(result.count == 4)
        #expect(result[2] is PlacesPage)
        #expect(result[3] is RecapUnavailablePage)
    }

    /// 一緒に写った人がいる時は、行った場所のページの次に人のページが出て、写真の多い順の人が並ぶ。PCC を使えなかった時も理由のページの前に出す
    @Test(arguments: [nil, RecapUnavailableReason.networkFailure])
    func peoplePageFollowsPlacesPage(unavailableReason: RecapUnavailableReason?) throws {
        let people = [RecapPerson(photoCount: 5, faceImage: nil), RecapPerson(photoCount: 3, faceImage: nil)]
        let result = pages(
            yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]),
            unavailableReason: unavailableReason,
            places: [RecapPlace(month: 1, name: "鎌倉市")],
            people: people
        )
        #expect(result[2] is PlacesPage)
        #expect(try #require(result[3] as? PeoplePage).people == people)
        #expect(unavailableReason == nil ? result[4] is MonthlyHighlightPage : result[4] is RecapUnavailablePage)
    }

    /// 一緒に写った人がいない時は、人のページを出さない
    @Test func noPeoplePageWithoutPeople() {
        #expect(!pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: nil).contains { $0 is PeoplePage })
    }

    /// 顔を調べている間の 3 つの点は、どの時刻でも濃い点がちょうど 1 つで、左から順に濃い点が移り、3 つ目の後は 1 つ目に戻る。時刻は 0.4 秒の区切りの真ん中で見る (区切りちょうどは浮動小数点の割り算の誤差でどちらの点にもなり得るため)
    @Test func findingDotsLightUpOneAtATimeInOrder() {
        #expect(
            [0.2, 0.6, 1.0, 1.4, 1.8].map { elapsedSeconds in
                (0..<3).filter { PeoplePage.findingDotOpacity(dotIndex: $0, elapsedSeconds: elapsedSeconds) == 1 }
            } == [[0], [1], [2], [0], [1]]
        )
    }

    /// 顔を調べ終える前に開いた振り返り (keepsPeoplePage が true) は、調べている間 (nil)・誰もいなかった (空)・人がいた、のどれでも
    /// 同じ位置 (行った場所のページの次) に人のページがあり、ページの数が変わらない (開いた後に調べ終えても、再生の時計が数えたページの数とずれないため)
    @Test func peoplePageKeepsItsPlaceWhileFindingFaces() throws {
        let yearEvaluations = YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)])
        let places = [RecapPlace(month: 1, name: "鎌倉市")]
        let people = [RecapPerson(photoCount: 5, faceImage: nil)]
        let finding = pages(yearEvaluations: yearEvaluations, unavailableReason: nil, places: places, people: nil, keepsPeoplePage: true)
        let foundNobody = pages(yearEvaluations: yearEvaluations, unavailableReason: nil, places: places, people: [], keepsPeoplePage: true)
        let found = pages(yearEvaluations: yearEvaluations, unavailableReason: nil, places: places, people: people, keepsPeoplePage: true)
        #expect(try #require(finding[3] as? PeoplePage).people == nil)
        #expect(try #require(foundNobody[3] as? PeoplePage).people == [])
        #expect(try #require(found[3] as? PeoplePage).people == people)
        #expect(Set([finding.count, foundNobody.count, found.count]).count == 1)
        #expect(finding[4] is MonthlyHighlightPage)
    }

    /// まとめの画像の場所の数は、行った場所のページと同じく、月が違っても同じ地名を 1 つと数える
    @Test func sharePagePlaceCountCountsDistinctNames() throws {
        #expect(
            try #require(
                pages(
                    yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]),
                    unavailableReason: nil,
                    places: [RecapPlace(month: 1, name: "鎌倉市"), RecapPlace(month: 8, name: "鎌倉市"), RecapPlace(month: 8, name: "京都市")]
                ).last as? ShareSummaryPage
            ).placeCount == 2
        )
    }

    /// 顔を調べている間 (nil) は、keepsPeoplePage が false でも人のページを出す (探していることを書く)
    @Test func findingPeoplePageIsShownEvenWithoutKeeping() throws {
        #expect(try #require(pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: nil, people: nil).last as? PeoplePage).people == nil)
    }

    /// 評価があれば、ページ 1・2 の後に、評価のある月ごとのページ 5 (月の順)・ページ 6・ページ 7・ページ 8 が並ぶ。評価の無い月 (2 月) のページは無い
    @Test func evaluationsAddHighlightPagesForMonthsWithEvaluations() throws {
        let result = pages(
            yearEvaluations: YearEvaluations(
                year: 2026,
                evaluations: [evaluation(identifier: "photo-3-10", score: 90), evaluation(identifier: "photo-1-10", score: 50), evaluation(identifier: "photo-1-20", score: 70)]
            ),
            unavailableReason: nil
        )
        #expect(result.count == 7)
        #expect(result[0] is PhotoCountPage)
        #expect(result[1] is MonthlyPhotoCountPage)
        let january = try #require(result[2] as? MonthlyHighlightPage)
        #expect(january.month == 1)
        #expect(january.highlights.map(\.assetLocalIdentifier) == ["photo-1-20", "photo-1-10"])
        #expect(try #require(result[3] as? MonthlyHighlightPage).month == 3)
        #expect(try #require(result[4] as? YearHighlightsPage).highlights.map(\.assetLocalIdentifier) == ["photo-3-10", "photo-1-20", "photo-1-10"])
        let summary = try #require(result[5] as? YearSummaryPage)
        #expect(summary.photoCount == 3)
        #expect(summary.busiestMonth == 1)
        let share = try #require(result[6] as? ShareSummaryPage)
        #expect(share.actions == [.toggleSharedPlacesAndPeople, .shareSummaryImage, .shareVideo])
        #expect(share.highlights == summary.highlights)
        #expect(share.photoCount == 3)
        #expect(share.monthlyCounts == [2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(share.placeCount == 0)
    }

    /// 写真ライブラリに無い写真 (消された写真) の評価は、どのページにも出ない
    @Test func evaluationsOfDeletedPhotosAreLeftOut() throws {
        let result = pages(
            yearEvaluations: YearEvaluations(
                year: 2026,
                evaluations: [
                    evaluation(identifier: "photo-1-10", score: 50),
                    PhotoEvaluation(assetLocalIdentifier: "deleted", score: 99, awardTitle: "賞", comment: "講評", evaluatedAt: .distantPast, capturedAt: photos[0].creationDate),
                ]
            ),
            unavailableReason: nil
        )
        #expect(try #require(result[2] as? MonthlyHighlightPage).highlights.map(\.assetLocalIdentifier) == ["photo-1-10"])
        #expect(try #require(result[3] as? YearHighlightsPage).highlights.map(\.assetLocalIdentifier) == ["photo-1-10"])
    }

    /// 評価が無く PCC を使えなかった時は、ページ 1・2 の後に理由を伝えるページが 1 つだけ並ぶ
    @Test func unavailableReasonReplacesHighlightPagesWithoutEvaluations() throws {
        let result = pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: .networkFailure)
        #expect(result.count == 3)
        #expect(try #require(result[2] as? RecapUnavailablePage).reason == .networkFailure)
    }

    /// 評価があっても、PCC を使えなかった理由がある時 (評価の途中で上限に止められた時) は、ページ 5〜8 の代わりに理由のページを 1 つ出す (issue #28 の「やること」6)
    @Test func unavailableReasonReplacesHighlightPagesEvenWithEvaluations() throws {
        let result = pages(
            yearEvaluations: YearEvaluations(year: 2026, evaluations: [evaluation(identifier: "photo-1-10", score: 50)]),
            unavailableReason: .quotaLimitReached(resetDate: nil)
        )
        #expect(result.count == 3)
        #expect(try #require(result[2] as? RecapUnavailablePage).reason == .quotaLimitReached(resetDate: nil))
    }

    /// 評価も理由も無い時 (候補にできる写真が無い年) は、ページ 1・2 だけ
    @Test func onlyCountPagesWithoutEvaluationsOrReason() {
        #expect(pages(yearEvaluations: YearEvaluations(year: 2026, evaluations: []), unavailableReason: nil).count == 2)
    }

    /// ページ 7 には、今の 12 選について書いたひとことだけを出す。12 選が変わった後の古いひとことは出さない
    @Test func summaryShowsOnlyCurrentYearComment() throws {
        let evaluations = [evaluation(identifier: "photo-1-10", score: 50), evaluation(identifier: "photo-3-10", score: 90)]
        // 今の 12 選 (点数の高い順) と同じ並びのひとこと
        #expect(
            try #require(
                pages(
                    yearEvaluations: YearEvaluations(
                        year: 2026,
                        evaluations: evaluations,
                        yearComment: YearComment(text: "今のひとこと", highlightAssetLocalIdentifiers: ["photo-3-10", "photo-1-10"], requestedAt: .now)
                    ),
                    unavailableReason: nil
                ).first { $0 is YearSummaryPage } as? YearSummaryPage
            ).yearComment == "今のひとこと"
        )
        // 並びが今の 12 選と違う古いひとこと
        #expect(
            try #require(
                pages(
                    yearEvaluations: YearEvaluations(
                        year: 2026,
                        evaluations: evaluations,
                        yearComment: YearComment(text: "古いひとこと", highlightAssetLocalIdentifiers: ["photo-1-10", "photo-3-10"], requestedAt: .now)
                    ),
                    unavailableReason: nil
                ).first { $0 is YearSummaryPage } as? YearSummaryPage
            ).yearComment == nil
        )
    }

    /// 入れ替えた並びの 12 選がページ 6・7 に出て、ページ 6 は選び直しに使う月ごとの評価済みの写真 (12 選の写真も含み、月ごとのハイライトの枚数で切らない) を持つ
    @Test func selectionIsUsedAndYearPageHasMonthlyEvaluations() throws {
        var tuning = RecapTuning.standard
        tuning.highlightCount = 1
        tuning.monthlyHighlightCount = 1
        let yearPage = try #require(
            recapPages(
                year: 2026,
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: YearEvaluations(
                    year: 2026,
                    evaluations: [evaluation(identifier: "photo-1-10", score: 50), evaluation(identifier: "photo-1-20", score: 70), evaluation(identifier: "photo-3-10", score: 90)],
                    selectedHighlightAssetLocalIdentifiers: ["photo-1-10"]
                ),
                unavailableReason: nil,
                photoImages: [:],
                places: [],
                placesMap: nil,
                people: [],
                keepsPeoplePage: false,
                tuning: tuning
            ).first { $0 is YearHighlightsPage } as? YearHighlightsPage
        )
        #expect(yearPage.highlights.map(\.assetLocalIdentifier) == ["photo-1-10"])
        #expect(yearPage.monthlyEvaluations.map { $0.map(\.assetLocalIdentifier) } == [["photo-1-20", "photo-1-10"], [], ["photo-3-10"], [], [], [], [], [], [], [], [], []])
        #expect(yearPage.actions == [.swapYearHighlight])
    }

    /// ページに描く写真は、月ごとのハイライトと 12 選の写真で、写真ライブラリに無い写真は含まない
    @Test func photoIdentifiersCoverMonthlyAndYearHighlights() {
        var tuning = RecapTuning.standard
        tuning.monthlyHighlightCount = 1
        tuning.highlightCount = 1
        #expect(
            recapPhotoAssetLocalIdentifiers(
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: YearEvaluations(
                    year: 2026,
                    evaluations: [
                        evaluation(identifier: "photo-1-10", score: 50),
                        evaluation(identifier: "photo-1-20", score: 70),
                        evaluation(identifier: "photo-3-10", score: 10),
                        PhotoEvaluation(assetLocalIdentifier: "deleted", score: 99, awardTitle: "賞", comment: "講評", evaluatedAt: .distantPast, capturedAt: photos[0].creationDate),
                    ],
                    selectedHighlightAssetLocalIdentifiers: ["photo-1-10"]
                ),
                unavailableReason: nil,
                tuning: tuning
            ) == ["photo-1-10", "photo-1-20", "photo-3-10"]
        )
    }

    /// PCC を使えなかった理由のすべての種類
    private nonisolated static let unavailableReasons: [RecapUnavailableReason] = [
        .networkFailure, .quotaLimitReached(resetDate: nil), .serviceUnavailable, .deviceNotEligible, .systemNotReady,
    ]

    /// 1 月と 3 月に評価が 1 枚ずつあり、1 月の写真を 12 選に選んだ年。理由が無ければ photo-1-10 と photo-3-10 をページに描く
    private var evaluationsOfJanuaryAndMarch: YearEvaluations {
        YearEvaluations(
            year: 2026,
            evaluations: [
                evaluation(identifier: "photo-1-10", score: 50),
                evaluation(identifier: "photo-3-10", score: 10),
            ],
            selectedHighlightAssetLocalIdentifiers: ["photo-1-10"]
        )
    }

    /// PCC を使えなかった理由がある時は、評価があってもページに描く写真が無い (理由のページだけを出す recapPages と同じ)。
    /// 理由を出す前に、出さない写真を読んで待たせないため (issue #38)
    @Test(arguments: unavailableReasons)
    func photoIdentifiersAreEmptyWhenUnavailable(unavailableReason: RecapUnavailableReason) {
        #expect(
            recapPhotoAssetLocalIdentifiers(
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: evaluationsOfJanuaryAndMarch,
                unavailableReason: unavailableReason,
                tuning: .standard
            ).isEmpty
        )
    }

    /// PCC を使えなかった理由がある時は、写真を 1 枚も読まない (理由のページを出す前に、出さない写真を iCloud から読んで待たせないため。issue #38)
    @Test(arguments: unavailableReasons)
    func loadsNoPhotoImageWhenUnavailable(unavailableReason: RecapUnavailableReason) async {
        let loadImageCalls = LoadImageCalls()
        #expect(
            (await loadRecapPhotoImages(
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: evaluationsOfJanuaryAndMarch,
                unavailableReason: unavailableReason,
                tuning: .standard,
                excluding: [],
                loadImage: { assetLocalIdentifier, longEdgePixels in
                    await loadImageCalls.append(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels)
                    return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: 1)
                }
            )).isEmpty
        )
        #expect(await loadImageCalls.calls.isEmpty)
    }

    /// ページに描く写真は、同時に tuning.concurrentScanCount 枚まで読む (1 枚ずつ順に読む分だけ振り返りが開くのが遅れないため。issue #66)
    @Test(arguments: [1, 2])
    func loadsPhotoImagesUpToConcurrentScanCount(concurrentScanCount: Int) async {
        let counter = ConcurrencyCounter()
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = concurrentScanCount
        #expect(
            (await loadRecapPhotoImages(
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: YearEvaluations(
                    year: 2026,
                    evaluations: [
                        evaluation(identifier: "photo-1-10", score: 50),
                        evaluation(identifier: "photo-1-20", score: 70),
                        evaluation(identifier: "photo-3-10", score: 10),
                    ],
                    selectedHighlightAssetLocalIdentifiers: []
                ),
                unavailableReason: nil,
                tuning: tuning,
                excluding: [],
                loadImage: { assetLocalIdentifier, _ in
                    counter.enter()
                    // 20 ミリ秒: 3 枚の読み出しが重なる間を作り、同時に読んだ数の最大を数えるため
                    try? await Task.sleep(for: .milliseconds(20))
                    counter.leave()
                    return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: 1)
                }
            )).count == 3
        )
        #expect(counter.maximum == concurrentScanCount)
    }

    /// 理由が無い時は、ページに描く写真のうち excluding に無いものだけを、ページに描く大きさで 1 回ずつ読む。読めなかった写真は返さない
    @Test func loadsPhotoImagesNotExcludedWhenAvailable() async {
        let loadImageCalls = LoadImageCalls()
        #expect(
            Set(
                (await loadRecapPhotoImages(
                    photos: photos,
                    calendar: tokyoCalendar,
                    yearEvaluations: YearEvaluations(
                        year: 2026,
                        evaluations: [
                            evaluation(identifier: "photo-1-10", score: 50),
                            evaluation(identifier: "photo-1-20", score: 70),
                            evaluation(identifier: "photo-3-10", score: 10),
                        ],
                        selectedHighlightAssetLocalIdentifiers: ["photo-1-10"]
                    ),
                    unavailableReason: nil,
                    tuning: .standard,
                    excluding: ["photo-1-20"],
                    loadImage: { assetLocalIdentifier, longEdgePixels in
                        await loadImageCalls.append(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels)
                        guard assetLocalIdentifier != "photo-3-10" else { throw CancellationError() }
                        return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: 1)
                    }
                )).keys
            ) == ["photo-1-10"]
        )
        let calls = await loadImageCalls.calls
        #expect(calls.map(\.assetLocalIdentifier).sorted() == ["photo-1-10", "photo-3-10"])
        #expect(calls.allSatisfy { $0.longEdgePixels == recapPagePhotoLongEdgePixels })
    }

    /// 振り返りを開く画面 (MainActor) から呼んでも、写真を読む loadImage を主スレッドの外で呼ぶ
    /// (主スレッドで写真を縮めると、振り返りが開くまで待つ間の画面の動きが止まるため。issue #67)
    @MainActor @Test func loadsPhotoImagesOffMainThreadWhenCalledFromMainActor() async {
        let loadImageCalls = LoadImageThreadCalls()
        #expect(
            (await loadRecapPhotoImages(
                photos: photos,
                calendar: tokyoCalendar,
                yearEvaluations: evaluationsOfJanuaryAndMarch,
                unavailableReason: nil,
                tuning: .standard,
                excluding: [],
                loadImage: { assetLocalIdentifier, longEdgePixels in
                    await loadImageCalls.append(isMainThread: isOnMainThread())
                    return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels)
                }
            )).count == 2
        )
        #expect(await loadImageCalls.isMainThreadList == [false, false])
    }

    /// 選び直しの画面 (MainActor) から呼んでも、写真を読む loadImage を主スレッドの外で、ページの写真と同じ長辺のピクセル数で呼ぶ
    /// (主スレッドで写真を縮めると、読む間の格子のスクロールと操作が止まるため)
    @MainActor @Test func loadsSwapChoiceImageOffMainThreadWhenCalledFromMainActor() async {
        let loadImageCalls = LoadImageThreadCalls()
        #expect(
            (await loadRecapSwapChoiceImage(assetLocalIdentifier: "photo-1-10") { assetLocalIdentifier, longEdgePixels in
                await loadImageCalls.append(isMainThread: isOnMainThread())
                return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels)
            }).map { max($0.width, $0.height) } == recapPagePhotoLongEdgePixels
        )
        #expect(await loadImageCalls.isMainThreadList == [false])
    }

    /// 選び直しの写真を読めなかった時は nil を返す (灰色の四角のまま残すため)
    @Test func swapChoiceImageIsNilWhenLoadFails() async {
        #expect(
            await loadRecapSwapChoiceImage(assetLocalIdentifier: "photo-1-10") { _, _ in
                throw CocoaError(.fileReadUnknown)
            } == nil
        )
    }
}

/// 今のスレッドが主スレッドか。async の文脈から Thread.isMainThread を直に読めないため同期の関数に分け、呼んだ所のスレッドで読むよう nonisolated にしている (既定の MainActor だと主スレッドへ移ってから読むため)
nonisolated func isOnMainThread() -> Bool {
    Thread.isMainThread
}

/// loadRecapPhotoImages・loadRecapSwapChoiceImage が loadImage を呼んだ時に主スレッドだったかを、呼ばれた順に覚える
private actor LoadImageThreadCalls {
    /// 呼ばれた順の、主スレッドだったか
    private(set) var isMainThreadList: [Bool] = []

    /// 1 回の呼び出しが主スレッドだったかを覚える
    func append(isMainThread: Bool) {
        isMainThreadList.append(isMainThread)
    }
}

/// loadRecapPhotoImages が loadImage に渡した識別子と長辺のピクセル数を、呼ばれた順に覚える
private actor LoadImageCalls {
    /// 呼ばれた順の (識別子, 長辺のピクセル数)
    private(set) var calls: [(assetLocalIdentifier: String, longEdgePixels: Int)] = []

    /// 1 回の呼び出しを覚える
    func append(assetLocalIdentifier: String, longEdgePixels: Int) {
        calls.append((assetLocalIdentifier, longEdgePixels))
    }
}
