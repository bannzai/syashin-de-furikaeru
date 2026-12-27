import CoreGraphics
import Foundation
import FoundationModels
import Synchronization

/// PCC を使えず、月ごとのハイライト・12 選・まとめのページを作れない理由
nonisolated enum RecapUnavailableReason: Hashable, Sendable {
    /// 端末が PCC に対応していない
    case deviceNotEligible
    /// 端末の準備 (Apple Intelligence の設定・モデルの準備) ができていない
    case systemNotReady
    /// PCC の利用の上限に達した。resetDate は上限が解ける時刻 (PCC が返さない時は nil)
    case quotaLimitReached(resetDate: Date?)
    /// PCC と通信できなかった
    case networkFailure
    /// PCC が受け付けなかった
    case serviceUnavailable
}

/// 振り返りを作る流れ (候補を 1 枚ずつ PCC で評価して保存する) の終わり方
nonisolated struct RecapEvaluationResult: Equatable, Sendable {
    /// 候補を渡し終えたか、上限で止めたか、やめたか
    let end: PCCMeasurementEnd
    /// PCC を使えなかった理由。上限で止めた時はその理由。この回で 1 枚も評価が返らず、通信できなかった・受け付けられなかった写真があった時は、最後のその理由。
    /// それ以外は nil (一部の写真だけが通信できなかった時は、PCC を使えた回として扱う)
    let unavailableReason: RecapUnavailableReason?
}

/// PCC (PrivateCloudComputeLanguageModel) を今使えない理由を返す。使える時は nil
nonisolated func privateCloudComputeUnavailableReason() -> RecapUnavailableReason? {
    switch PrivateCloudComputeLanguageModel().availability {
    case .available:
        nil
    case .unavailable(.deviceNotEligible):
        .deviceNotEligible
    case .unavailable(.systemNotReady):
        .systemNotReady
    // 今後足される理由は、端末の準備の問題として扱う (利用者が設定で解けるかもしれない側に倒す)
    case .unavailable:
        .systemNotReady
    }
}

/// candidateAssetLocalIdentifiers (photos から loadRecapCandidates で選んだ候補) のうち、store の year 年に評価も断られた記録もまだ無い候補だけを、tuning の値で PCC に 1 枚ずつ評価させ、
/// 評価が返るたびに store に保存する (撮った日時は写真の creationDate、評価が返った時刻は now())。
/// PCC が評価を断った写真は、断られたことを store に保存し、次から PCC に渡さない。候補のうち答えが出ている (評価か断られた記録を保存してある) 枚数と候補の枚数を、始める時と保存するたびに onProgress に渡す。
/// 評価を写真ごとに呼ぶ処理は measurePCC と同じ (同時に呼ぶ数・上限で止める・やめた時に進行中の結果を捨てる)。
/// 候補を渡し終えた時 (end が finished) は、続けて requestYearComment で 1 年のひとことを書かせて保存する (今のひとことが今の 12 選のものなら書かせない。PCC を使えなかった回も書かせない)。
/// loadImage・generate・generateYearComment は、本物は loadPhotoImage・generatePhotoEvaluationWithPrivateCloudCompute・generateYearCommentWithPrivateCloudCompute、
/// テストと開発者メニューの見本では決まった値を返す処理を渡す。保存してある評価を読めない時はエラーを投げ、評価を始めない。
/// 返った評価か断られた記録を保存できなかった時は、残りの候補の写真を読まず PCC にも渡さずに止め、ひとことを書かせずに RecapEvaluationSaveError を投げる
/// (保存できないまま PCC の利用の上限を使わないため。それまでに保存できた評価は残る)
nonisolated func evaluateRecap(
    photos: [LibraryPhoto],
    candidateAssetLocalIdentifiers: [String],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    store: YearEvaluationsStore,
    loadImage: @escaping @Sendable (String, Int) async throws -> CGImage,
    generate: @escaping @Sendable (CGImage, String) async throws -> PhotoEvaluationContent,
    generateYearComment: @escaping @Sendable (String, String) async throws -> String,
    now: @escaping @Sendable () -> Date,
    onProgress: @escaping @Sendable (_ evaluatedCount: Int, _ candidateCount: Int) async -> Void
) async throws -> RecapEvaluationResult {
    let photosByIdentifier = Dictionary(photos.map { ($0.localIdentifier, $0) }) { first, _ in first }
    let answeredIdentifiers = answeredAssetLocalIdentifiers(yearEvaluations: try await store.load(year: year))
    let remaining = candidateAssetLocalIdentifiers.filter { !answeredIdentifiers.contains($0) }.compactMap { photosByIdentifier[$0] }
    await onProgress(candidateAssetLocalIdentifiers.count - remaining.count, candidateAssetLocalIdentifiers.count)
    let lastFailure = LastFailureBox()
    let saveFailure = SaveFailureBox()
    let end = await measurePCC(
        photoIdentifiers: remaining.map(\.localIdentifier),
        tuning: tuning,
        // 保存に失敗した後は、写真を読む前と PCC を呼ぶ直前に CancellationError を投げる (measurePCC はその写真を結果に入れず、次の候補も渡さない)。
        // 失敗した時に既に PCC に渡していた写真 (同時に呼ぶ数が 2 以上の時) の評価は保存を試みる (PCC の利用の上限を使った評価を捨てないため)
        loadImage: { photoIdentifier, longEdgePixels in
            try await runUnlessSaveFailed(saveFailure: saveFailure) {
                try await loadImage(photoIdentifier, longEdgePixels)
            }
        },
        generate: { image, instructions in
            try await runUnlessSaveFailed(saveFailure: saveFailure) {
                try await generate(image, instructions)
            }
        },
        onResult: { result in
            // order は photoIdentifiers の中での 1 からの順番
            let photo = remaining[result.order - 1]
            do {
                let saved: YearEvaluations
                if let content = result.evaluation {
                    lastFailure.recordSaved()
                    saved = try await store.add(
                        evaluation: PhotoEvaluation(
                            assetLocalIdentifier: photo.localIdentifier,
                            score: content.score,
                            awardTitle: content.awardTitle,
                            comment: content.comment,
                            evaluatedAt: now(),
                            capturedAt: photo.creationDate
                        ),
                        year: year
                    )
                } else if result.errorKind == .guardrailViolation || result.errorKind == .refusal {
                    saved = try await store.add(refusedAssetLocalIdentifier: photo.localIdentifier, year: year)
                } else {
                    lastFailure.record(errorKind: result.errorKind)
                    return
                }
                await onProgress(
                    answeredAssetLocalIdentifiers(yearEvaluations: saved).intersection(candidateAssetLocalIdentifiers).count,
                    candidateAssetLocalIdentifiers.count
                )
            } catch {
                saveFailure.record(error: error)
            }
        }
    )
    if let error = saveFailure.error {
        throw RecapEvaluationSaveError(underlying: error)
    }
    // PCC を使えなかった回 (この回で 1 枚も評価できず通信できなかった・受け付けられなかった) は理由のページだけを出すため、ひとことを書かせない
    if end == .finished, lastFailure.reasonWithoutSaved == nil, let yearEvaluations = try? await store.load(year: year) {
        let highlights = libraryYearHighlights(photos: photos, yearEvaluations: yearEvaluations, highlightCount: tuning.highlightCount)
        if !isYearCommentCurrent(yearComment: yearEvaluations.yearComment, highlights: highlights) {
            _ = await requestYearComment(highlights: highlights, year: year, tuning: tuning, store: store, requestedAt: now(), generateYearComment: generateYearComment)
        }
    }
    if case .quotaLimitReached(let resetDate) = end {
        return RecapEvaluationResult(end: end, unavailableReason: .quotaLimitReached(resetDate: resetDate))
    }
    return RecapEvaluationResult(end: end, unavailableReason: lastFailure.reasonWithoutSaved)
}

/// 評価が得られなかった写真のうち PCC を使えなかったことを表す最後の理由と、評価が返った写真があったかを持つ。measurePCC の onResult が別のスレッドから呼び得るため、Mutex で守る
private nonisolated final class LastFailureBox: Sendable {
    /// 最後に通信できなかった・受け付けられなかった理由
    private let state = Mutex<RecapUnavailableReason?>(nil)
    /// 評価が返った写真があったか
    private let hasEvaluation = Mutex(false)

    /// 評価が返った写真が無い時だけ、最後の理由を返す
    var reasonWithoutSaved: RecapUnavailableReason? {
        hasEvaluation.withLock { $0 } ? nil : state.withLock { $0 }
    }

    /// 評価が返った写真があったことを記録する
    func recordSaved() {
        hasEvaluation.withLock { $0 = true }
    }

    /// errorKind が通信できなかった・受け付けられなかったことを表す時だけ、最後の理由にする
    func record(errorKind: PCCMeasurementErrorKind?) {
        switch errorKind {
        case .networkFailure:
            state.withLock { $0 = .networkFailure }
        case .serviceUnavailable:
            state.withLock { $0 = .serviceUnavailable }
        case .imageLoadFailed, .quotaLimitReached, .timedOut, .guardrailViolation, .refusal, .other, nil:
            break
        }
    }
}

/// 振り返りを作る流れ (evaluateRecap) で、PCC が返した評価か断られた記録を保存できずに止めたことを表すエラー
nonisolated struct RecapEvaluationSaveError: Error {
    /// 保存先 (YearEvaluationsStore) が投げたエラー
    let underlying: any Error
}

/// 振り返りを作る流れで、評価か断られた記録を保存できなかった最初のエラーを持つ。measurePCC の onResult と、loadImage・generate を呼ぶ子のタスクが別のスレッドから読むため、Mutex で守る
nonisolated final class SaveFailureBox: Sendable {
    /// 最初に保存できなかった時のエラー。保存できている間は nil
    private let state = Mutex<(any Error)?>(nil)

    /// 最初に保存できなかった時のエラー。保存できている間は nil
    var error: (any Error)? {
        state.withLock { $0 }
    }

    /// 保存できなかったエラーを記録する。既に記録してあれば最初のエラーを残す
    func record(error: any Error) {
        state.withLock { $0 = $0 ?? error }
    }

    /// 保存に失敗した後なら CancellationError を投げる
    func throwCancellationIfFailed() throws {
        if error != nil {
            throw CancellationError()
        }
    }
}

/// saveFailure に保存の失敗が記録されていなければ operation を実行して結果を返す。記録されていれば operation を実行せずに CancellationError を投げる
nonisolated func runUnlessSaveFailed<Value>(
    saveFailure: SaveFailureBox,
    operation: () async throws -> Value
) async throws -> Value {
    try saveFailure.throwCancellationIfFailed()
    return try await operation()
}

/// highlights (今の 12 選) の賞の名前と講評から、PCC に渡す 1 年のひとことの依頼の文を作る。写真そのものと写真ライブラリの識別子は入れない
nonisolated func yearCommentPrompt(highlights: [PhotoEvaluation]) -> String {
    highlights.enumerated().map { index, evaluation in
        "\(index + 1). \(evaluation.awardTitle): \(evaluation.comment)"
    }
    .joined(separator: "\n")
}

/// highlights (今の 12 選) の賞の名前と講評を、tuning.yearCommentInstructions の指示文で generateYearComment に渡して 1 年のひとことを書かせ、
/// store の year 年のファイルに保存し、保存したひとことを返す。保存するひとことの 12 選の並びと頼んだ時刻は、頼んだ時の highlights と requestedAt にする
/// (返答が届いた時の値にしない。頼んでいる間に入れ替えた・評価し直した 12 選に、古いひとことが出ないようにするため)。
/// highlights が空の時・tuning.requestTimeoutSeconds 秒のうちに返らない時・失敗した時・保存できなかった時は nil を返す (ひとこと無しで出す)
nonisolated func requestYearComment(
    highlights: [PhotoEvaluation],
    year: Int,
    tuning: RecapTuning,
    store: YearEvaluationsStore,
    requestedAt: Date,
    generateYearComment: @escaping @Sendable (String, String) async throws -> String
) async -> YearComment? {
    guard !highlights.isEmpty else { return nil }
    guard
        let text = try? await firstResult(
            timeoutSeconds: tuning.requestTimeoutSeconds,
            operation: { try await generateYearComment(yearCommentPrompt(highlights: highlights), tuning.yearCommentInstructions) }
        )
    else { return nil }
    let yearComment = YearComment(text: text, highlightAssetLocalIdentifiers: highlights.map(\.assetLocalIdentifier), requestedAt: requestedAt)
    guard (try? await store.save(yearComment: yearComment, year: year)) == true else { return nil }
    return yearComment
}

/// prompt (12 選の賞の名前と講評) と instructions (指示文) を PCC (PrivateCloudComputeLanguageModel) に渡し、1 年のひとことを書かせて返す。
/// 写真は渡さない。ひとことを書かせる呼び出し先は PCC だけにする (端末の外で写真から得た情報を読ませる先は PCC だけ。.claude/rules/keep-photo-data-within-apple.md)。PCC のエラーはそのまま投げる
nonisolated func generateYearCommentWithPrivateCloudCompute(prompt: String, instructions: String) async throws -> String {
    try await LanguageModelSession(model: PrivateCloudComputeLanguageModel(), instructions: instructions)
        .respond(to: prompt)
        .content
}

/// yearEvaluations の評価のうち photos (写真ライブラリにある写真) の評価から作った、今の 1 年のハイライト (12 選)。
/// 写真ライブラリから消された写真は 12 選に入れない (documents/design/data-structure/2026-12-06.html の「6. 1 年のハイライト」)
nonisolated func libraryYearHighlights(photos: [LibraryPhoto], yearEvaluations: YearEvaluations, highlightCount: Int) -> [PhotoEvaluation] {
    let libraryAssetLocalIdentifiers = Set(photos.map(\.localIdentifier))
    return yearHighlights(
        evaluations: yearEvaluations.evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) },
        selectedAssetLocalIdentifiers: yearEvaluations.selectedHighlightAssetLocalIdentifiers,
        highlightCount: highlightCount
    )
}

/// 「残りも選んでから見る」を出すか。評価が 1 枚以上あり (一度は評価を始めた)、候補 (candidateAssetLocalIdentifiers) のうち yearEvaluations に評価も断られた記録も無いものが残っている時に true
nonisolated func hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: [String], yearEvaluations: YearEvaluations) -> Bool {
    !yearEvaluations.evaluations.isEmpty && !answeredAssetLocalIdentifiers(yearEvaluations: yearEvaluations).isSuperset(of: candidateAssetLocalIdentifiers)
}

/// 「振り返りを見る」(continuesEvaluation が false) で、保存してある評価 (savedEvaluationCount 枚) があれば評価せずに開くかを返す。
/// 「残りも選んでから見る」(true) の時と、評価が 0 枚の年は false (評価してから開く)
nonisolated func opensRecapWithoutEvaluation(continuesEvaluation: Bool, savedEvaluationCount: Int) -> Bool {
    !continuesEvaluation && savedEvaluationCount > 0
}

/// 「残りも選んでから見る」を押せるか。振り返りを開く途中 (isLoadingRecap) と、1 年のひとことを書かせている間 (isRequestingYearComment) は押せない
/// (ひとことを書かせている間に評価を終えると、評価の流れもひとことを書かせて同時に 2 回になるため)
nonisolated func isContinueEvaluationEnabled(isLoadingRecap: Bool, isRequestingYearComment: Bool) -> Bool {
    !isLoadingRecap && !isRequestingYearComment
}

/// 振り返りを開くための値を読み終えた後に、振り返りを開くか (opens) と、開いた後に 1 年のひとことを書かせるか (requestsYearComment) を返す。
/// isOnScreen は最初の画面が出ているか、unavailableReason はこの回に PCC を使えなかった理由。
/// 画面を離れていた時はどちらも false (画面に出ていない所から全画面の振り返りを出さないため)。
/// PCC を使えなかった回 (上限に達した・通信できなかった) は理由のページだけを出すため、開いてもひとことは書かせない (書かせても見せず、上限の後に PCC を呼ぶことになるため)
nonisolated func recapOpeningAfterLoading(isOnScreen: Bool, unavailableReason: RecapUnavailableReason?) -> (opens: Bool, requestsYearComment: Bool) {
    (isOnScreen, isOnScreen && unavailableReason == nil)
}

/// 開いている振り返りの 1 年のひとことを書かせに行くかを、今 PCC を使えない理由 (currentUnavailableReason。使える時は nil) から返す。
/// 端末が PCC に対応していない・準備ができていない時は false (保存してある評価で開いた時に、失敗する呼び出しをしないため)。
/// 上限・通信の失敗・受け付けられなかった時は true (開く前に PCC を呼ばないと分からず、本物の判定 privateCloudComputeUnavailableReason もこれらは返さないため)
nonisolated func requestsYearComment(currentUnavailableReason: RecapUnavailableReason?) -> Bool {
    switch currentUnavailableReason {
    case .deviceNotEligible, .systemNotReady:
        false
    case .quotaLimitReached, .networkFailure, .serviceUnavailable, nil:
        true
    }
}

/// store の year の評価を返す。読めないファイル (評価に撮った日時を足す前の形で保存したファイルを含む) は消して、評価が 0 件の一覧を返す
/// (公開の前で、読めないファイルは作り直してよいため。issue #28 の「やること」1)
nonisolated func loadYearEvaluationsResettingUnreadable(store: YearEvaluationsStore, year: Int) async -> YearEvaluations {
    do {
        return try await store.load(year: year)
    } catch {
        try? await store.delete(year: year)
        return YearEvaluations(year: year, evaluations: [])
    }
}
