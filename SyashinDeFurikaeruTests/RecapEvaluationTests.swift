import CoreGraphics
import Foundation
import FoundationModels
import Testing

@testable import SyashinDeFurikaeru

/// 写真を読んだ識別子・保存した枚数を、別々のタスクから集める入れ物
private actor RecapEvaluationRecorder {
    /// 写真を読んだ識別子 (読んだ順)
    private(set) var loadedIdentifiers: [String] = []
    /// onProgress に渡された (保存してある枚数, 候補の枚数) (渡された順)
    private(set) var progress: [(evaluatedCount: Int, candidateCount: Int)] = []
    /// 1 年のひとことの依頼で渡された文
    private(set) var yearCommentPrompts: [String] = []
    /// PCC (の偽物) に写真の評価を頼んだ回数
    private(set) var generateCount = 0

    /// PCC に写真の評価を頼んだ回数を 1 増やす
    func recordGenerate() {
        generateCount += 1
    }

    /// 写真を読んだ識別子を足す
    func recordLoad(identifier: String) {
        loadedIdentifiers.append(identifier)
    }

    /// onProgress に渡された値を足す
    func recordProgress(evaluatedCount: Int, candidateCount: Int) {
        progress.append((evaluatedCount, candidateCount))
    }

    /// 1 年のひとことの依頼で渡された文を足す
    func recordYearCommentPrompt(prompt: String) {
        yearCommentPrompts.append(prompt)
    }
}

/// 振り返りを作る流れ (evaluateRecap) のテスト。偽物の PCC と見本の写真を渡し、テストごとに作った一時ディレクトリを保存先にする
struct RecapEvaluationTests {
    /// このテストだけが使う一時ディレクトリ
    private let directory = FileManager.default.temporaryDirectory.appending(path: "RecapEvaluationTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    /// 1 月から 4 月の 15 日に 1 枚ずつ撮った 4 枚の写真 (どれも候補になる)
    private let photos = (1...4).map { (month: Int) in
        LibraryPhoto(
            localIdentifier: "photo-\(month)",
            creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: 15, hour: 12))!,
            isFavorite: false,
            isScreenshot: false
        )
    }
    /// 評価が返った時刻として渡す時刻
    private let now = Date(timeIntervalSince1970: 1_767_225_600)

    /// 同時に呼ぶ数を 1 にした調整する値 (評価が写真の順に 1 枚ずつ返るようにする)
    private var tuning: RecapTuning {
        var tuning = RecapTuning.standard
        tuning.concurrentRequestCount = 1
        return tuning
    }

    /// 識別子 photo-<月> の写真を、幅が 10 × 月 ピクセルの画像として読む偽物。読んだ識別子を recorder に記録する
    private func loadImage(recorder: RecapEvaluationRecorder) -> @Sendable (String, Int) async throws -> CGImage {
        { identifier, _ in
            await recorder.recordLoad(identifier: identifier)
            return try sampleImage(sampleIdentifier: identifier, longEdgePixels: 10 * (Int(identifier.split(separator: "-").last ?? "") ?? 0))
        }
    }

    /// 画像の幅を点数にした評価を返す PCC の偽物 (photo-<月> の点数は 10 × 月)
    private let generate: @Sendable (CGImage, String) async throws -> PhotoEvaluationContent = { image, _ in
        PhotoEvaluationContent(score: image.width, awardTitle: "賞 \(image.width)", comment: "講評 \(image.width)")
    }

    /// store を保存先にして photos を評価する。generate と generateYearComment は差し替えられ、nil の時は self.generate と、ひとことを返して依頼の文を記録する偽物を使う
    private func evaluate(
        store: YearEvaluationsStore,
        recorder: RecapEvaluationRecorder,
        // nil: ほとんどのテストは既定の偽物で足り、差し替えるテストだけが渡すため
        generate: (@Sendable (CGImage, String) async throws -> PhotoEvaluationContent)? = nil,
        // nil: ひとことの失敗を確かめるテストだけが渡すため
        generateYearComment: (@Sendable (String, String) async throws -> String)? = nil,
        // nil: 同時に呼ぶ数を変えるテストだけが渡すため
        tuning: RecapTuning? = nil
    ) async throws -> RecapEvaluationResult {
        try await evaluateRecap(
            photos: photos,
            candidateAssetLocalIdentifiers: selectCandidates(photos: photos, analyses: [:], tuning: tuning ?? self.tuning, year: 2026, calendar: tokyoCalendar),
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning ?? self.tuning,
            store: store,
            loadImage: loadImage(recorder: recorder),
            generate: generate ?? self.generate,
            generateYearComment: generateYearComment ?? { prompt, _ in
                await recorder.recordYearCommentPrompt(prompt: prompt)
                return "ひとこと"
            },
            now: { [now] in now },
            onProgress: { await recorder.recordProgress(evaluatedCount: $0, candidateCount: $1) }
        )
    }

    /// 評価が 1 枚ずつ保存され、そのたびに保存した枚数が進み具合として渡る。撮った日時は写真の撮影日時になる
    @Test func savesEvaluationsOneByOne() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()

        #expect(try await evaluate(store: store, recorder: recorder) == RecapEvaluationResult(end: .finished, unavailableReason: nil))
        #expect(await recorder.progress.map(\.evaluatedCount) == [0, 1, 2, 3, 4])
        #expect(await recorder.progress.allSatisfy { $0.candidateCount == 4 })
        let saved = try await store.load(year: 2026)
        #expect(saved.evaluations.map(\.assetLocalIdentifier) == ["photo-1", "photo-2", "photo-3", "photo-4"])
        #expect(saved.evaluations.map(\.score) == [10, 20, 30, 40])
        #expect(saved.evaluations.map(\.capturedAt) == photos.map(\.creationDate))
        #expect(saved.evaluations.allSatisfy { $0.evaluatedAt == now })
    }

    /// 最後まで終わると、12 選の賞の名前と講評から書かせた 1 年のひとことが、12 選の並びと頼んだ時刻と一緒に保存される
    @Test func savesYearCommentAfterFinishing() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()

        _ = try await evaluate(store: store, recorder: recorder)

        #expect(
            try await store.load(year: 2026).yearComment
                == YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["photo-4", "photo-3", "photo-2", "photo-1"], requestedAt: now)
        )
        #expect(await recorder.yearCommentPrompts == ["1. 賞 40: 講評 40\n2. 賞 30: 講評 30\n3. 賞 20: 講評 20\n4. 賞 10: 講評 10"])
    }

    /// 1 年のひとことを書かせるのに失敗した時は、ひとこと無しで終わり、評価は残る
    @Test func finishesWithoutYearCommentWhenCommentFails() async throws {
        /// PCC がひとことを書けなかったことを表す偽物のエラー
        struct CommentFailed: Error {}
        let store = YearEvaluationsStore(directory: directory)

        #expect(try await evaluate(store: store, recorder: RecapEvaluationRecorder(), generateYearComment: { _, _ in throw CommentFailed() }).end == .finished)
        let saved = try await store.load(year: 2026)
        #expect(saved.yearComment == nil)
        #expect(saved.evaluations.count == 4)
    }

    /// 評価を保存できなくなったら、残りの候補を PCC に渡さずに止め、ひとことを書かせずに保存のエラーを投げる。保存できていた評価は残る
    @Test func stopsAndThrowsWhenSavingFails() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()

        await #expect(throws: RecapEvaluationSaveError.self) {
            try await evaluate(store: store, recorder: recorder) { [directory] image, _ in
                await recorder.recordGenerate()
                if image.width == 20 {
                    // 2 枚目の評価を返す前に、保存先のディレクトリを書き込めなくする (読み出しはできるまま。空き容量が足りない時と同じく、書き込みだけが失敗する)
                    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            }
        }
        #expect(await recorder.generateCount == 2)
        #expect(await recorder.yearCommentPrompts.isEmpty)
        #expect(await recorder.progress.map(\.evaluatedCount) == [0, 1])
        #expect(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier) == ["photo-1"])
    }

    /// 同時に 2 枚ずつ頼んでいて 1 枚目から保存できない時は、既に PCC に渡していた 2 枚の後で止め、残りの写真は読まない。評価は 1 枚も残らない
    @Test func stopsBeforeReadingRemainingPhotosWhenFirstSaveFails() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()
        // 評価を始める前から保存先のディレクトリを書き込めなくする (読み出しはできるので、保存してある評価の読み出しは通る)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))
        var concurrentTuning = tuning
        concurrentTuning.concurrentRequestCount = 2

        await #expect(throws: RecapEvaluationSaveError.self) {
            try await evaluate(
                store: store,
                recorder: recorder,
                generate: { image, _ in
                    await recorder.recordGenerate()
                    // 2 枚とも PCC に渡されてから評価を返す (1 枚目の保存の失敗より前に 2 枚目が PCC に渡っている状態を、タスクの始まる順に依らず作るため)
                    while await recorder.generateCount < 2 {
                        await Task.yield()
                    }
                    return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
                },
                tuning: concurrentTuning
            )
        }
        #expect(await recorder.generateCount == 2)
        #expect(await Set(recorder.loadedIdentifiers) == ["photo-1", "photo-2"])
        #expect(await recorder.yearCommentPrompts.isEmpty)
        #expect(await recorder.progress.map(\.evaluatedCount) == [0])
        #expect(try await store.load(year: 2026).evaluations.isEmpty)
    }

    /// 保存の失敗が記録されていれば、渡した処理 (写真を読む・PCC を呼ぶ) を実行せずに CancellationError を投げる
    @Test func runUnlessSaveFailedSkipsOperationAfterSaveFailed() async throws {
        /// 保存先が投げたことにする偽物のエラー
        struct SaveFailed: Error {}
        let saveFailure = SaveFailureBox()
        saveFailure.record(error: SaveFailed())
        let recorder = RecapEvaluationRecorder()

        await #expect(throws: CancellationError.self) {
            try await runUnlessSaveFailed(saveFailure: saveFailure) {
                await recorder.recordGenerate()
            }
        }
        #expect(await recorder.generateCount == 0)
    }

    /// 保存の失敗が記録されていなければ、渡した処理を実行して結果を返す
    @Test func runUnlessSaveFailedRunsOperationWithoutSaveFailure() async throws {
        let recorder = RecapEvaluationRecorder()

        #expect(
            try await runUnlessSaveFailed(saveFailure: SaveFailureBox()) {
                await recorder.recordGenerate()
                return await recorder.generateCount
            } == 1
        )
    }

    /// 途中でやめると、そこまでの評価が残り、ひとことは書かせない
    @Test func cancellingKeepsEvaluationsSoFar() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()
        let task = Task {
            // 3 枚目からは、取り消されるまで返らない PCC
            try await evaluate(store: store, recorder: recorder) { image, _ in
                if image.width >= 30 {
                    try await Task.sleep(for: .seconds(3600))
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            }
        }
        // 2 枚目を保存し終えるまで待ってから取り消す
        while await recorder.progress.last?.evaluatedCount != 2 {
            await Task.yield()
        }
        task.cancel()

        #expect(try await task.value == RecapEvaluationResult(end: .cancelled, unavailableReason: nil))
        let saved = try await store.load(year: 2026)
        #expect(saved.evaluations.map(\.assetLocalIdentifier) == ["photo-1", "photo-2"])
        #expect(saved.yearComment == nil)
        #expect(await recorder.yearCommentPrompts.isEmpty)
    }

    /// 続きは、保存してある写真を評価し直さず、残りの候補だけを評価する。進み具合は保存してある枚数から始まる
    @Test func continuingSkipsSavedPhotos() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let saved = PhotoEvaluation(assetLocalIdentifier: "photo-2", score: 99, awardTitle: "前の賞", comment: "前の講評", evaluatedAt: .distantPast, capturedAt: photos[1].creationDate)
        try await store.add(evaluation: saved, year: 2026)
        let recorder = RecapEvaluationRecorder()

        _ = try await evaluate(store: store, recorder: recorder)

        #expect(await recorder.loadedIdentifiers == ["photo-1", "photo-3", "photo-4"])
        #expect(await recorder.progress.map(\.evaluatedCount) == [1, 2, 3, 4])
        #expect(try await store.load(year: 2026).evaluations.first == saved)
    }

    /// PCC が上限のエラーを返すと残りを渡さずに止まり、そこまでの評価が残り、理由に上限が返る
    @Test func stopsAtQuotaLimitKeepingEvaluationsSoFar() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let resetDate = Date(timeIntervalSince1970: 1_800_000_000)
        let recorder = RecapEvaluationRecorder()

        #expect(
            try await evaluate(store: store, recorder: recorder) { image, _ in
                if image.width == 30 {
                    throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(resetDate: resetDate, debugDescription: "limit"))
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            } == RecapEvaluationResult(end: .quotaLimitReached(resetDate: resetDate), unavailableReason: .quotaLimitReached(resetDate: resetDate))
        )
        #expect(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier) == ["photo-1", "photo-2"])
        #expect(await recorder.loadedIdentifiers == ["photo-1", "photo-2", "photo-3"])
        #expect(try await store.load(year: 2026).yearComment == nil)
    }

    /// どの写真も通信できなかった時は、評価を保存せず、理由に通信できなかったことが返る
    @Test func reportsNetworkFailureWhenNoPhotoIsEvaluated() async throws {
        let store = YearEvaluationsStore(directory: directory)
        #expect(
            try await evaluate(store: store, recorder: RecapEvaluationRecorder()) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline"))
            } == RecapEvaluationResult(end: .finished, unavailableReason: .networkFailure)
        )
        #expect(try await store.load(year: 2026).evaluations.isEmpty)
    }

    /// 保存してある評価があり、続きの回の写真が全部通信できなかった時は、理由に通信できなかったことが返り、ひとことを書かせない (理由のページだけを出す回のため)
    @Test func doesNotRequestCommentWhenContinuationCannotReachPCC() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(
            evaluation: PhotoEvaluation(assetLocalIdentifier: "photo-1", score: 10, awardTitle: "賞", comment: "講評", evaluatedAt: .distantPast, capturedAt: photos[0].creationDate),
            year: 2026
        )
        let recorder = RecapEvaluationRecorder()

        #expect(
            try await evaluate(store: store, recorder: recorder) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline"))
            } == RecapEvaluationResult(end: .finished, unavailableReason: .networkFailure)
        )
        #expect(await recorder.yearCommentPrompts.isEmpty)
        #expect(try await store.load(year: 2026).yearComment == nil)
    }

    /// 一部の写真だけが通信できなかった時は、評価できた写真を残し、PCC を使えた回として理由を返さない
    @Test func partialNetworkFailureIsNotUnavailableReason() async throws {
        let store = YearEvaluationsStore(directory: directory)
        #expect(
            try await evaluate(store: store, recorder: RecapEvaluationRecorder()) { image, _ in
                if image.width == 10 {
                    throw PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline"))
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            } == RecapEvaluationResult(end: .finished, unavailableReason: nil)
        )
        #expect(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier) == ["photo-2", "photo-3", "photo-4"])
    }

    /// PCC が評価を断った (安全のための制限に当たった・モデルが断った) 写真のほかを評価し終えたら、残りの候補が無いことになり、もう一度評価を始めても断られた写真を読まず PCC にも渡さない
    @Test(arguments: [
        LanguageModelError.guardrailViolation(.init(debugDescription: "guardrail")),
        LanguageModelError.refusal(.init(explanation: "refused", debugDescription: "refusal")),
    ]) func refusedPhotoIsNotRemainingAndIsNotSentAgain(error: LanguageModelError) async throws {
        let store = YearEvaluationsStore(directory: directory)
        #expect(
            try await evaluate(store: store, recorder: RecapEvaluationRecorder()) { image, _ in
                if image.width == 20 {
                    throw error
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            } == RecapEvaluationResult(end: .finished, unavailableReason: nil)
        )
        #expect(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier) == ["photo-1", "photo-3", "photo-4"])
        #expect(!hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: photos.map(\.localIdentifier), yearEvaluations: try await store.load(year: 2026)))

        let secondRecorder = RecapEvaluationRecorder()
        _ = try await evaluate(store: store, recorder: secondRecorder) { image, _ in
            await secondRecorder.recordGenerate()
            return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
        }
        #expect(await secondRecorder.loadedIdentifiers.isEmpty)
        #expect(await secondRecorder.generateCount == 0)
    }

    /// 断られた写真も評価を終えた枚数に数え、進み具合が候補の枚数まで進む。続きから始めた時も、断られた写真を含む枚数から始まる
    @Test func progressCountsRefusedPhotos() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let recorder = RecapEvaluationRecorder()
        _ = try await evaluate(store: store, recorder: recorder) { image, _ in
            if image.width == 20 {
                throw LanguageModelError.refusal(.init(explanation: "refused", debugDescription: "refusal"))
            }
            return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
        }
        #expect(await recorder.progress.map(\.evaluatedCount) == [0, 1, 2, 3, 4])

        let secondRecorder = RecapEvaluationRecorder()
        _ = try await evaluate(store: store, recorder: secondRecorder)
        #expect(await secondRecorder.progress.map(\.evaluatedCount) == [4])
    }

    /// 候補ではない写真の評価と断られた記録が保存してあっても、進み具合には候補の分だけを数え、候補の枚数を超えない
    @Test func progressIgnoresSavedPhotosThatAreNotCandidates() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(
            evaluation: PhotoEvaluation(assetLocalIdentifier: "not-candidate-1", score: 50, awardTitle: "賞", comment: "講評", evaluatedAt: now, capturedAt: now),
            year: 2026
        )
        try await store.add(refusedAssetLocalIdentifier: "not-candidate-2", year: 2026)

        let recorder = RecapEvaluationRecorder()
        _ = try await evaluate(store: store, recorder: recorder)
        #expect(await recorder.progress.map(\.evaluatedCount) == [0, 1, 2, 3, 4])
    }

    /// 断られた記録を保存できない時も、評価を保存できない時と同じく、残りの候補を PCC に渡さずに止めて保存のエラーを投げる
    @Test func stopsAndThrowsWhenSavingRefusalFails() async throws {
        let recorder = RecapEvaluationRecorder()
        // 評価を始める前から保存先のディレクトリを書き込めなくする (読み出しはできる)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))

        await #expect(throws: RecapEvaluationSaveError.self) {
            try await evaluate(store: YearEvaluationsStore(directory: directory), recorder: recorder) { _, _ in
                await recorder.recordGenerate()
                throw LanguageModelError.refusal(.init(explanation: "refused", debugDescription: "refusal"))
            }
        }
        #expect(await recorder.generateCount == 1)
        #expect(await recorder.yearCommentPrompts.isEmpty)
    }

    /// 断られたのではない失敗 (通信できない・受け付けられない・時間切れや呼び過ぎを表す LanguageModelError・そのほか) の写真は残りの候補に数え、もう一度評価を始めた時に PCC に渡す
    @Test(
        arguments: [
            PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline")),
            PrivateCloudComputeLanguageModel.Error.serviceUnavailable(.init(debugDescription: "busy")),
            PhotoEvaluationTimeoutError(),
            LanguageModelError.timeout(.init(debugDescription: "timeout")),
            LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "rate")),
            URLError(.unknown),
        ] as [any Error]) func otherFailuresStayRemainingAndAreSentAgain(error: any Error) async throws
    {
        let store = YearEvaluationsStore(directory: directory)
        _ = try await evaluate(store: store, recorder: RecapEvaluationRecorder()) { image, _ in
            if image.width == 20 {
                throw error
            }
            return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
        }

        #expect(hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: photos.map(\.localIdentifier), yearEvaluations: try await store.load(year: 2026)))

        let secondRecorder = RecapEvaluationRecorder()
        _ = try await evaluate(store: store, recorder: secondRecorder)
        #expect(await secondRecorder.loadedIdentifiers == ["photo-2"])
        #expect(!hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: photos.map(\.localIdentifier), yearEvaluations: try await store.load(year: 2026)))
    }

    /// 保存してある評価が読めない時は、評価を始めずにエラーを投げる
    @Test func throwsWithoutEvaluatingWhenSavedFileIsBroken() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))
        let recorder = RecapEvaluationRecorder()

        await #expect(throws: DecodingError.self) {
            try await evaluate(store: YearEvaluationsStore(directory: directory), recorder: recorder)
        }
        #expect(await recorder.loadedIdentifiers.isEmpty)
    }

    /// 候補がすべて評価済みで、今の 12 選について書いたひとことが保存してある時は、写真を読まず、ひとことも書かせ直さない
    @Test func doesNotRequestCommentWhenCurrentCommentExists() async throws {
        let store = YearEvaluationsStore(directory: directory)
        for (index, photo) in photos.enumerated() {
            try await store.add(
                evaluation: PhotoEvaluation(
                    assetLocalIdentifier: photo.localIdentifier,
                    score: 10 * (index + 1),
                    awardTitle: "賞",
                    comment: "講評",
                    evaluatedAt: .distantPast,
                    capturedAt: photo.creationDate
                ),
                year: 2026
            )
        }
        // 点数の高い順 (photo-4 から) の 12 選について、評価より後に頼んだひとこと
        let current = YearComment(text: "前のひとこと", highlightAssetLocalIdentifiers: ["photo-4", "photo-3", "photo-2", "photo-1"], requestedAt: now)
        try await store.save(yearComment: current, year: 2026)
        let recorder = RecapEvaluationRecorder()

        #expect(try await evaluate(store: store, recorder: recorder) == RecapEvaluationResult(end: .finished, unavailableReason: nil))
        #expect(await recorder.loadedIdentifiers.isEmpty)
        #expect(await recorder.yearCommentPrompts.isEmpty)
        #expect(try await store.load(year: 2026).yearComment == current)
    }

    /// どの写真も PCC が受け付けなかった時は、理由に受け付けなかったことが返る
    @Test func reportsServiceUnavailable() async throws {
        #expect(
            try await evaluate(store: YearEvaluationsStore(directory: directory), recorder: RecapEvaluationRecorder()) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.serviceUnavailable(.init(debugDescription: "unavailable"))
            } == RecapEvaluationResult(end: .finished, unavailableReason: .serviceUnavailable)
        )
    }

    /// 時間内に返らなかった写真は、PCC を使えなかった理由にしない (評価できなかった写真として飛ばすだけ)
    @Test func timeoutIsNotUnavailableReason() async throws {
        var tuning = self.tuning
        tuning.requestTimeoutSeconds = 1
        let store = YearEvaluationsStore(directory: directory)

        // #expect の中に書くと、マクロの展開が大きすぎてコンパイラが式を型検査できない (CI の run 47629385991 の「failed to produce diagnostic」) ため変数に置く
        let result = try await evaluateRecap(
            photos: photos,
            candidateAssetLocalIdentifiers: selectCandidates(photos: photos, analyses: [:], tuning: tuning, year: 2026, calendar: tokyoCalendar),
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning,
            store: store,
            loadImage: loadImage(recorder: RecapEvaluationRecorder()),
            generate: { image, _ in
                if image.width == 10 {
                    try await Task.sleep(for: .seconds(3600))
                }
                return PhotoEvaluationContent(score: image.width, awardTitle: "賞", comment: "講評")
            },
            generateYearComment: { _, _ in "ひとこと" },
            now: { [now] in now },
            onProgress: { _, _ in }
        )

        #expect(result == RecapEvaluationResult(end: .finished, unavailableReason: nil))
        #expect(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier) == ["photo-2", "photo-3", "photo-4"])
    }
}

/// 1 年のひとことを書かせる処理 (requestYearComment) のテスト
struct RequestYearCommentTests {
    /// このテストだけが使う一時ディレクトリ
    private let directory = FileManager.default.temporaryDirectory.appending(path: "RequestYearCommentTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    /// 頼んだ時刻
    private let requestedAt = Date(timeIntervalSince1970: 1_767_225_600)
    /// 1 枚の 12 選
    private let highlight = PhotoEvaluation(assetLocalIdentifier: "first", score: 80, awardTitle: "賞", comment: "講評", evaluatedAt: .distantPast, capturedAt: .distantPast)

    /// 頼んでいる間に利用者が入れ替えた並びを上書きせず、ひとことには頼んだ時の並びと時刻を保存する
    @Test func keepsSelectionSavedWhileRequesting() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: highlight, year: 2026)

        let yearComment = await requestYearComment(
            highlights: [highlight],
            year: 2026,
            tuning: .standard,
            store: store,
            requestedAt: requestedAt
        ) { _, _ in
            // PCC が返す前に、利用者が 12 選を入れ替えた
            try await store.save(selectedHighlightAssetLocalIdentifiers: ["other"], year: 2026)
            return "ひとこと"
        }

        let expected = YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: requestedAt)
        #expect(yearComment == expected)
        let saved = try await store.load(year: 2026)
        #expect(saved.selectedHighlightAssetLocalIdentifiers == ["other"])
        #expect(saved.yearComment == expected)
    }

    /// 12 選が空の時は PCC を呼ばずに nil を返す
    @Test func returnsNilWithoutHighlights() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: highlight, year: 2026)

        #expect(
            await requestYearComment(highlights: [], year: 2026, tuning: .standard, store: store, requestedAt: requestedAt) { _, _ in
                Issue.record("12 選が空なのに PCC を呼んだ")
                return "ひとこと"
            } == nil
        )
        #expect(try await store.load(year: 2026).yearComment == nil)
    }

    /// 頼んでいる間にファイルが消された時は、ひとことだけのファイルを作らずに nil を返す
    @Test func returnsNilWhenFileWasDeletedWhileRequesting() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: highlight, year: 2026)

        #expect(
            await requestYearComment(highlights: [highlight], year: 2026, tuning: .standard, store: store, requestedAt: requestedAt) { _, _ in
                try await store.delete(year: 2026)
                return "ひとこと"
            } == nil
        )
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "2026.json").path(percentEncoded: false)))
    }

    /// tuning.requestTimeoutSeconds 秒のうちに返らない時は nil を返し、ひとことを保存しない
    @Test func returnsNilWhenRequestTimesOut() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: highlight, year: 2026)
        var tuning = RecapTuning.standard
        tuning.requestTimeoutSeconds = 1

        #expect(
            await requestYearComment(highlights: [highlight], year: 2026, tuning: tuning, store: store, requestedAt: requestedAt) { _, _ in
                try await Task.sleep(for: .seconds(3600))
                return "ひとこと"
            } == nil
        )
        #expect(try await store.load(year: 2026).yearComment == nil)
    }
}
