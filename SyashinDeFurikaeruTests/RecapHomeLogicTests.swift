import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 1 月から 3 月の 15 日に 1 枚ずつ撮った 3 枚の写真 (どれも候補になる)
private let homePhotos = (1...3).map { (month: Int) in
    LibraryPhoto(
        localIdentifier: "photo-\(month)",
        creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: 15, hour: 12))!,
        isFavorite: false,
        isScreenshot: false
    )
}

/// homePhotos の index 番目の写真に score の点数を付けた評価。評価が返った時刻は .distantPast
private func homeEvaluation(index: Int, score: Int) -> PhotoEvaluation {
    PhotoEvaluation(
        assetLocalIdentifier: homePhotos[index].localIdentifier,
        score: score,
        awardTitle: "賞",
        comment: "講評",
        evaluatedAt: .distantPast,
        capturedAt: homePhotos[index].creationDate
    )
}

/// 最初の画面の判定 (hasRemainingRecapCandidates・opensRecapWithoutEvaluation・libraryYearHighlights) のテスト
struct RecapHomeDecisionTests {
    /// 評価が 1 枚以上あり、評価も断られた記録も無い候補が残る時だけ「残りも選んでから見る」を出す
    @Test func remainingCandidatesNeedSomeEvaluationsAndSomeUnevaluated() {
        let candidates = homePhotos.map(\.localIdentifier)
        #expect(hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: candidates, yearEvaluations: YearEvaluations(year: 2026, evaluations: [homeEvaluation(index: 0, score: 50)])))
        #expect(!hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: candidates, yearEvaluations: YearEvaluations(year: 2026, evaluations: (0..<3).map { homeEvaluation(index: $0, score: 50) })))
        #expect(!hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: candidates, yearEvaluations: YearEvaluations(year: 2026, evaluations: [])))
    }

    /// 評価の無い候補が断られた写真だけの時は「残りも選んでから見る」を出さず、断られてもいない候補が残る時は出す
    @Test func refusedCandidatesAreNotRemaining() {
        let candidates = homePhotos.map(\.localIdentifier)
        #expect(
            !hasRemainingRecapCandidates(
                candidateAssetLocalIdentifiers: candidates,
                yearEvaluations: YearEvaluations(year: 2026, evaluations: [homeEvaluation(index: 0, score: 50)], refusedAssetLocalIdentifiers: Array(candidates.dropFirst()))
            )
        )
        #expect(
            hasRemainingRecapCandidates(
                candidateAssetLocalIdentifiers: candidates,
                yearEvaluations: YearEvaluations(year: 2026, evaluations: [homeEvaluation(index: 0, score: 50)], refusedAssetLocalIdentifiers: [candidates[1]])
            )
        )
    }

    /// 「振り返りを見る」は評価が保存してあれば評価せずに開き、「残りも選んでから見る」と評価が 0 枚の年は評価してから開く
    @Test func opensWithoutEvaluationOnlyWhenStartingWithSavedEvaluations() {
        #expect(opensRecapWithoutEvaluation(continuesEvaluation: false, savedEvaluationCount: 1))
        #expect(!opensRecapWithoutEvaluation(continuesEvaluation: false, savedEvaluationCount: 0))
        #expect(!opensRecapWithoutEvaluation(continuesEvaluation: true, savedEvaluationCount: 1))
    }

    /// 「残りも選んでから見る」は、振り返りを開く途中でもひとことを書かせている間でもない時だけ押せる
    @Test func continueEvaluationIsEnabledOnlyWhenIdle() {
        #expect(isContinueEvaluationEnabled(isLoadingRecap: false, isRequestingYearComment: false))
        #expect(!isContinueEvaluationEnabled(isLoadingRecap: true, isRequestingYearComment: false))
        #expect(!isContinueEvaluationEnabled(isLoadingRecap: false, isRequestingYearComment: true))
    }

    /// 画面を離れていた時は、PCC を使えた回でも振り返りを開かず、ひとことも書かせない
    @Test func recapOpeningAfterLoadingDoesNothingOffScreen() {
        #expect(recapOpeningAfterLoading(isOnScreen: false, unavailableReason: nil) == (opens: false, requestsYearComment: false))
        #expect(recapOpeningAfterLoading(isOnScreen: false, unavailableReason: .networkFailure) == (opens: false, requestsYearComment: false))
    }

    /// 画面に出ている時は開き、ひとことを書かせるのは PCC を使えた回 (理由が nil) だけ
    @Test func recapOpeningAfterLoadingRequestsYearCommentOnlyWithoutUnavailableReason() {
        #expect(recapOpeningAfterLoading(isOnScreen: true, unavailableReason: nil) == (opens: true, requestsYearComment: true))
        for reason: RecapUnavailableReason in [.deviceNotEligible, .systemNotReady, .quotaLimitReached(resetDate: nil), .networkFailure, .serviceUnavailable] {
            #expect(recapOpeningAfterLoading(isOnScreen: true, unavailableReason: reason) == (opens: true, requestsYearComment: false))
        }
    }

    /// 開いている振り返りのひとことは、端末が PCC に対応していない・準備ができていない時だけ書かせに行かない
    @Test func requestsYearCommentStopsOnlyForDeviceAndSystem() {
        #expect(!requestsYearComment(currentUnavailableReason: .deviceNotEligible))
        #expect(!requestsYearComment(currentUnavailableReason: .systemNotReady))
        #expect(requestsYearComment(currentUnavailableReason: .quotaLimitReached(resetDate: nil)))
        #expect(requestsYearComment(currentUnavailableReason: .networkFailure))
        #expect(requestsYearComment(currentUnavailableReason: .serviceUnavailable))
        #expect(requestsYearComment(currentUnavailableReason: nil))
    }

    /// 写真ライブラリから消された写真は、入れ替えた並びにあっても 12 選に入らない
    @Test func libraryHighlightsLeaveOutDeletedPhotos() {
        #expect(
            libraryYearHighlights(
                photos: homePhotos,
                yearEvaluations: YearEvaluations(
                    year: 2026, evaluations: [PhotoEvaluation(assetLocalIdentifier: "deleted", score: 99, awardTitle: "賞", comment: "講評", evaluatedAt: .distantPast, capturedAt: .distantPast), homeEvaluation(index: 1, score: 10)], selectedHighlightAssetLocalIdentifiers: ["deleted"]),
                highlightCount: 12
            ).map(\.assetLocalIdentifier) == ["photo-2"]
        )
    }
}

/// 読めないファイルを作り直して読む処理 (loadYearEvaluationsResettingUnreadable) のテスト
struct LoadYearEvaluationsResettingUnreadableTests {
    /// このテストだけが使う一時ディレクトリ
    private let directory = FileManager.default.temporaryDirectory.appending(path: "LoadResettingTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// 読めないファイルは消して、評価が 0 件の一覧を返す
    @Test func deletesUnreadableFileAndReturnsEmpty() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        #expect(await loadYearEvaluationsResettingUnreadable(store: YearEvaluationsStore(directory: directory), year: 2026) == YearEvaluations(year: 2026, evaluations: []))
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "2026.json").path(percentEncoded: false)))
    }

    /// 読めるファイルは消さずにそのまま返す
    @Test func returnsReadableFile() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: homeEvaluation(index: 0, score: 50), year: 2026)

        #expect(await loadYearEvaluationsResettingUnreadable(store: store, year: 2026).evaluations == [homeEvaluation(index: 0, score: 50)])
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "2026.json").path(percentEncoded: false)))
    }
}

/// 呼ばれた回数と渡された文を、別々のタスクから集める入れ物
private actor YearCommentCallRecorder {
    /// 渡された依頼の文 (呼ばれた順)
    private(set) var prompts: [String] = []

    /// 渡された依頼の文を足す
    func record(prompt: String) {
        prompts.append(prompt)
    }
}

/// 1 年のひとことを同時に 1 回だけ書かせる処理 (YearCommentRequester) のテスト
@MainActor
struct YearCommentRequesterTests {
    /// このテストだけが使う一時ディレクトリ
    private let directory = FileManager.default.temporaryDirectory.appending(path: "YearCommentRequesterTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    /// 頼んだ時刻として渡す時刻
    private let now = Date(timeIntervalSince1970: 1_767_225_600)

    /// store の評価から作った今の 12 選と、保存してあるひとこと
    private func current(store: YearEvaluationsStore) async -> (highlights: [PhotoEvaluation], yearComment: YearComment?)? {
        guard let yearEvaluations = try? await store.load(year: 2026) else { return nil }
        return (libraryYearHighlights(photos: homePhotos, yearEvaluations: yearEvaluations, highlightCount: 12), yearEvaluations.yearComment)
    }

    /// 評価を 3 枚保存した store
    private func storeWithEvaluations() async throws -> YearEvaluationsStore {
        let store = YearEvaluationsStore(directory: directory)
        for index in 0..<3 {
            try await store.add(evaluation: homeEvaluation(index: index, score: 10 * (index + 1)), year: 2026)
        }
        return store
    }

    /// 書かせている間にもう一度呼んでも、PCC は 1 回だけ呼ばれる
    @Test func secondCallWhileRequestingDoesNothing() async throws {
        let store = try await storeWithEvaluations()
        let requester = YearCommentRequester()
        let recorder = YearCommentCallRecorder()
        let (release, releaseContinuation) = AsyncStream<Void>.makeStream()
        let first = Task {
            await requester.requestIfNeeded(
                year: 2026,
                tuning: .standard,
                store: store,
                generateYearComment: { prompt, _ in
                    await recorder.record(prompt: prompt)
                    for await _ in release { break }
                    return "ひとこと"
                },
                now: { now },
                current: { await self.current(store: store) },
                onSaved: {}
            )
        }
        while await recorder.prompts.isEmpty {
            await Task.yield()
        }
        #expect(requester.isRequesting)

        await requester.requestIfNeeded(
            year: 2026,
            tuning: .standard,
            store: store,
            generateYearComment: { prompt, _ in
                await recorder.record(prompt: prompt)
                return "2 回目"
            },
            now: { now },
            current: { await self.current(store: store) },
            onSaved: {}
        )
        releaseContinuation.yield()
        await first.value

        #expect(await recorder.prompts.count == 1)
        #expect(!requester.isRequesting)
        #expect(try await store.load(year: 2026).yearComment?.text == "ひとこと")
    }

    /// 書かせている間に 12 選を入れ替えた時は、書かせ終えた後に入れ替えた 12 選についてもう一度書かせる
    @Test func requestsAgainWhenHighlightsChangedWhileRequesting() async throws {
        let store = try await storeWithEvaluations()
        let recorder = YearCommentCallRecorder()

        await YearCommentRequester().requestIfNeeded(
            year: 2026,
            tuning: .standard,
            store: store,
            generateYearComment: { prompt, _ in
                await recorder.record(prompt: prompt)
                if await recorder.prompts.count == 1 {
                    // 1 回目を書かせている間に、利用者が 12 選の並びを入れ替えた
                    try await store.save(selectedHighlightAssetLocalIdentifiers: ["photo-1"], year: 2026)
                }
                return "ひとこと \(await recorder.prompts.count)"
            },
            now: { now },
            current: { await self.current(store: store) },
            onSaved: {}
        )

        #expect(await recorder.prompts.count == 2)
        let saved = try await store.load(year: 2026)
        #expect(saved.yearComment?.text == "ひとこと 2")
        #expect(saved.yearComment?.highlightAssetLocalIdentifiers == ["photo-1", "photo-3", "photo-2"])
    }

    /// 書かせた後も条件に当たらない時 (評価の時刻が頼んだ時刻より後) は、同じ 12 選を書かせ続けずに 1 回で止める
    @Test func stopsWhenSameHighlightsStayNotCurrent() async throws {
        let store = try await storeWithEvaluations()
        let recorder = YearCommentCallRecorder()

        await YearCommentRequester().requestIfNeeded(
            year: 2026,
            tuning: .standard,
            store: store,
            generateYearComment: { prompt, _ in
                await recorder.record(prompt: prompt)
                return "ひとこと"
            },
            // 評価が返った時刻 (.distantPast) より前に頼んだことにする
            now: { .distantPast.addingTimeInterval(-1) },
            current: { await self.current(store: store) },
            onSaved: {}
        )

        #expect(await recorder.prompts.count == 1)
    }

    /// 書かせられなかった時はひとこと無しのままにし、onSaved を呼ばない
    @Test func stopsWithoutSavingWhenRequestFails() async throws {
        /// PCC がひとことを書けなかったことを表す偽物のエラー
        struct CommentFailed: Error {}
        let store = try await storeWithEvaluations()
        var savedCount = 0

        await YearCommentRequester().requestIfNeeded(
            year: 2026,
            tuning: .standard,
            store: store,
            generateYearComment: { _, _ in throw CommentFailed() },
            now: { now },
            current: { await self.current(store: store) },
            onSaved: { savedCount += 1 }
        )

        #expect(savedCount == 0)
        #expect(try await store.load(year: 2026).yearComment == nil)
    }

    /// 振り返りを閉じている時 (current が nil) は PCC を呼ばない
    @Test func doesNothingWhenRecapIsClosed() async throws {
        let store = try await storeWithEvaluations()
        let recorder = YearCommentCallRecorder()

        await YearCommentRequester().requestIfNeeded(
            year: 2026,
            tuning: .standard,
            store: store,
            generateYearComment: { prompt, _ in
                await recorder.record(prompt: prompt)
                return "ひとこと"
            },
            now: { now },
            current: { nil },
            onSaved: {}
        )

        #expect(await recorder.prompts.isEmpty)
    }
}

/// 読み直しを反映した順に、反映した値を集める入れ物
@MainActor
private final class AppliedReloadRecorder {
    /// 反映した値 (反映した順)
    private(set) var values: [String] = []

    /// 反映した値を足す
    func record(value: String) {
        values.append(value)
    }
}

/// 重なった読み直しのうち最後のものだけを反映する処理 (LatestReloadApplier) のテスト
@MainActor
struct LatestReloadApplierTests {
    /// 重ならない読み直しは、どれも反映する
    @Test func appliesEachReloadThatDoesNotOverlap() async {
        let applier = LatestReloadApplier()
        let recorder = AppliedReloadRecorder()

        await applier.reload(load: { "1 回目" }, apply: { recorder.record(value: $0) })
        await applier.reload(load: { "2 回目" }, apply: { recorder.record(value: $0) })

        #expect(recorder.values == ["1 回目", "2 回目"])
    }

    /// 先に始めた読み直しが後に始めた読み直しより遅れて終わった時は、先に始めた方の値を捨てる
    @Test func dropsOlderReloadThatFinishesAfterNewerReload() async {
        let applier = LatestReloadApplier()
        let recorder = AppliedReloadRecorder()
        let (release, releaseContinuation) = AsyncStream<Void>.makeStream()
        let (started, startedContinuation) = AsyncStream<Void>.makeStream()
        let older = Task {
            await applier.reload(
                load: {
                    startedContinuation.yield()
                    for await _ in release { break }
                    return "古い読み直し"
                },
                apply: { recorder.record(value: $0) }
            )
        }
        for await _ in started { break }

        await applier.reload(load: { "新しい読み直し" }, apply: { recorder.record(value: $0) })
        releaseContinuation.yield()
        await older.value

        #expect(recorder.values == ["新しい読み直し"])
    }
}

/// 開発者メニューの見本 (sampleRecapSources) の 1 年のひとことのテスト
struct SampleRecapYearCommentTests {
    /// PCC を使えない理由を選んだ見本では、ひとことを頼むとその理由を持ったエラーで失敗する
    @Test func failsWithSelectedUnavailableReason() async {
        do {
            _ = try await sampleRecapSources(photoCount: 3, placeSet: .mock, unavailableReason: .networkFailure, generation: 0, rejectsSaving: false, refusesFirstPhoto: false).generateYearComment("", "")
            Issue.record("理由を選んだ見本のひとことの依頼が失敗しなかった")
        } catch {
            #expect((error as? SampleRecapUnavailableError)?.reason == .networkFailure)
        }
    }

    /// 理由を選んでいない見本では、見本のひとことを返す
    @Test func returnsSampleYearCommentWithoutUnavailableReason() async throws {
        #expect(
            try await sampleRecapSources(photoCount: 3, placeSet: .mock, unavailableReason: nil, generation: 0, rejectsSaving: false, refusesFirstPhoto: false).generateYearComment("", "")
                == sampleRecapYearComment)
    }
}

/// 開発者メニューの見本 (sampleRecapSources) の評価のテスト
struct SampleRecapEvaluationTests {
    /// 「最初の 1 枚の評価を断らせる」を入れた見本では、最初に頼んだ 1 枚だけが断られ、2 枚目からは評価が返る
    @Test func refusesOnlyFirstPhoto() async throws {
        let sources = sampleRecapSources(photoCount: 3, placeSet: .mock, unavailableReason: nil, generation: 0, rejectsSaving: false, refusesFirstPhoto: true)
        let image = try sampleImage(sampleIdentifier: "photo-1", longEdgePixels: 10)
        do {
            _ = try await sources.generate(image, "")
            Issue.record("最初の 1 枚の評価が断られなかった")
        } catch {
            #expect(photoEvaluationFailure(error: error) == .refusal(description: "sample"))
        }
        #expect(try await sources.generate(image, "") == sampleRecapEvaluationContent(order: 1))
    }

    /// 入れていない見本では、最初の 1 枚から評価が返る
    @Test func returnsEvaluationForFirstPhotoWithoutRefusing() async throws {
        #expect(
            try await sampleRecapSources(photoCount: 3, placeSet: .mock, unavailableReason: nil, generation: 0, rejectsSaving: false, refusesFirstPhoto: false)
                .generate(sampleImage(sampleIdentifier: "photo-1", longEdgePixels: 10), "") == sampleRecapEvaluationContent(order: 0)
        )
    }
}

/// 開発者メニューの見本の保存先 (resetSampleRecapStores・sampleRecapUnwritableStore) のテスト。どれも同じ一時ディレクトリを使うため、順に実行する
@Suite(.serialized)
struct ResetSampleRecapStoresTests {
    /// 開発者メニューの見本の書き込めない保存先は、読み出しはできて評価の保存だけが失敗する
    @Test func sampleUnwritableStoreRejectsOnlyWriting() async throws {
        let store = sampleRecapUnwritableStore()

        #expect(try await store.load(year: 2026).evaluations.isEmpty)
        await #expect(throws: (any Error).self) {
            try await store.add(
                evaluation: PhotoEvaluation(assetLocalIdentifier: "photo-1", score: 10, awardTitle: "賞", comment: "講評", evaluatedAt: .now, capturedAt: .now),
                year: 2026
            )
        }
    }

    /// 前の番号の保存先の評価を消し、次の番号を返す。次の番号の保存先は空
    @Test func deletesPreviousGenerationsAndReturnsNextGeneration() async throws {
        try await sampleRecapStore(generation: 0).add(evaluation: homeEvaluation(index: 0, score: 50), year: 2026)

        #expect(resetSampleRecapStores(generation: 0) == 1)
        #expect(try await sampleRecapStore(generation: 0).load(year: 2026).evaluations.isEmpty)
        #expect(try await sampleRecapStore(generation: 1).load(year: 2026).evaluations.isEmpty)
    }

    /// 消すものが無い時も、次の番号を返す
    @Test func returnsNextGenerationWithoutDirectory() {
        _ = resetSampleRecapStores(generation: 4)
        #expect(resetSampleRecapStores(generation: 5) == 6)
    }
}
