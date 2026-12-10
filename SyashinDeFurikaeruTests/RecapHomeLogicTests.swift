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
    /// 評価が 1 枚以上あり、評価していない候補が残る時だけ「残りの写真からも選ぶ」を出す
    @Test func remainingCandidatesNeedSomeEvaluationsAndSomeUnevaluated() {
        let all = YearEvaluations(year: 2026, evaluations: (0..<3).map { homeEvaluation(index: $0, score: 50) })
        let none = YearEvaluations(year: 2026, evaluations: [])

        #expect(hasRemainingRecapCandidates(photos: homePhotos, yearEvaluations: YearEvaluations(year: 2026, evaluations: [homeEvaluation(index: 0, score: 50)]), year: 2026, calendar: tokyoCalendar, tuning: .standard))
        #expect(!hasRemainingRecapCandidates(photos: homePhotos, yearEvaluations: all, year: 2026, calendar: tokyoCalendar, tuning: .standard))
        #expect(!hasRemainingRecapCandidates(photos: homePhotos, yearEvaluations: none, year: 2026, calendar: tokyoCalendar, tuning: .standard))
    }

    /// 「振り返りを見る」は評価が保存してあれば評価せずに開き、「残りの写真からも選ぶ」と評価が 0 枚の年は評価してから開く
    @Test func opensWithoutEvaluationOnlyWhenStartingWithSavedEvaluations() {
        #expect(opensRecapWithoutEvaluation(continuesEvaluation: false, savedEvaluationCount: 1))
        #expect(!opensRecapWithoutEvaluation(continuesEvaluation: false, savedEvaluationCount: 0))
        #expect(!opensRecapWithoutEvaluation(continuesEvaluation: true, savedEvaluationCount: 1))
    }

    /// 「残りの写真からも選ぶ」は、振り返りを開く途中でもひとことを書かせている間でもない時だけ押せる
    @Test func continueEvaluationIsEnabledOnlyWhenIdle() {
        #expect(isContinueEvaluationEnabled(isLoadingRecap: false, isRequestingYearComment: false))
        #expect(!isContinueEvaluationEnabled(isLoadingRecap: true, isRequestingYearComment: false))
        #expect(!isContinueEvaluationEnabled(isLoadingRecap: false, isRequestingYearComment: true))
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
