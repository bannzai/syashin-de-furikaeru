import CoreGraphics
import Foundation
import FoundationModels
import Testing

@testable import SyashinDeFurikaeru

/// PCC の実測 (measurePCC)・集計 (summarize(results:))・書き出す JSON (pccMeasurementJSON(record:)) のテスト
struct PCCMeasurementTests {
    /// 順番 order の結果。responseSeconds 秒かかり、succeeded なら評価が、そうでなければ打ち切りが返ったもの
    private func result(order: Int, responseSeconds: Double?, succeeded: Bool) -> PCCMeasurementPhotoResult {
        PCCMeasurementPhotoResult(
            order: order,
            responseSeconds: responseSeconds,
            errorKind: succeeded ? nil : .timedOut,
            errorDescription: nil,
            quotaResetDate: nil,
            evaluation: succeeded ? samplePhotoEvaluationContent : nil
        )
    }

    /// 同時に呼ぶ数だけを変えた調整する値
    private func tuning(concurrentRequestCount: Int) -> RecapTuning {
        var tuning = RecapTuning.standard
        tuning.concurrentRequestCount = concurrentRequestCount
        return tuning
    }

    /// identifier ごとに幅の違う画像を返す、写真を読む処理の偽物。幅は photoIdentifiers の中の位置 + 1
    private func loadImage(photoIdentifiers: [String]) -> @Sendable (String, Int) async throws -> CGImage {
        { identifier, _ in
            try sampleImage(sampleIdentifier: identifier, longEdgePixels: (photoIdentifiers.firstIndex(of: identifier) ?? 0) + 1)
        }
    }

    @Test func summarizesSucceededAndFailedWithOddMedian() {
        #expect(
            summarize(results: [
                result(order: 1, responseSeconds: 3, succeeded: true),
                result(order: 2, responseSeconds: 30, succeeded: false),
                result(order: 3, responseSeconds: 1, succeeded: true),
                result(order: 4, responseSeconds: 8, succeeded: true),
                result(order: 5, responseSeconds: nil, succeeded: false),
            ])
                == PCCMeasurementSummary(succeededCount: 3, failedCount: 2, medianResponseSeconds: 3, maxResponseSeconds: 8)
        )
    }

    @Test func summarizesEvenMedianAsAverageOfMiddleTwo() {
        #expect(
            summarize(results: [
                result(order: 1, responseSeconds: 4, succeeded: true),
                result(order: 2, responseSeconds: 2, succeeded: true),
            ])
                == PCCMeasurementSummary(succeededCount: 2, failedCount: 0, medianResponseSeconds: 3, maxResponseSeconds: 4)
        )
    }

    @Test func summarizesNoSuccessWithoutResponseTimes() {
        #expect(
            summarize(results: [result(order: 1, responseSeconds: 30, succeeded: false)])
                == PCCMeasurementSummary(succeededCount: 0, failedCount: 1, medianResponseSeconds: nil, maxResponseSeconds: nil)
        )
        #expect(summarize(results: []) == PCCMeasurementSummary(succeededCount: 0, failedCount: 0, medianResponseSeconds: nil, maxResponseSeconds: nil))
    }

    @Test func summarizesSingleSuccess() {
        #expect(
            summarize(results: [result(order: 1, responseSeconds: 5, succeeded: true)])
                == PCCMeasurementSummary(succeededCount: 1, failedCount: 0, medianResponseSeconds: 5, maxResponseSeconds: 5)
        )
    }

    @Test func evaluatesEveryPhotoInOrderAndFinishes() async {
        let photoIdentifiers = ["a", "b", "c"]
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { _, _ in samplePhotoEvaluationContent },
                onResult: { await collector.append(result: $0) }
            )
                == .finished
        )
        let results = await collector.results
        #expect(results.map(\.order) == [1, 2, 3])
        #expect(results.allSatisfy { $0.evaluation == samplePhotoEvaluationContent && $0.responseSeconds != nil })
    }

    @Test func keepsAtMostConcurrentRequestCountCallsInFlight() async {
        let photoIdentifiers = ["a", "b", "c", "d", "e", "f"]
        let counter = InFlightCounter()
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 2),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { _, _ in
                    await counter.enter()
                    try await Task.sleep(for: .milliseconds(100))
                    await counter.leave()
                    return samplePhotoEvaluationContent
                },
                onResult: { _ in }
            )
                == .finished
        )
        #expect(await counter.maxInFlight == 2)
    }

    @Test func treatsConcurrentRequestCountBelowOneAsOne() async {
        let photoIdentifiers = ["a", "b"]
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 0),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { _, _ in samplePhotoEvaluationContent },
                onResult: { await collector.append(result: $0) }
            )
                == .finished
        )
        #expect(await collector.results.count == 2)
    }

    @Test func finishesWithoutResultsForNoPhotos() async {
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: [],
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: loadImage(photoIdentifiers: []),
                generate: { _, _ in samplePhotoEvaluationContent },
                onResult: { await collector.append(result: $0) }
            )
                == .finished
        )
        #expect(await collector.results.isEmpty)
    }

    @Test func stopsAtQuotaLimitAndSkipsRemainingPhotos() async {
        let photoIdentifiers = ["a", "b", "c", "d"]
        let resetDate = Date(timeIntervalSince1970: 1_800_000_000)
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { image, _ in
                    // 2 枚目 (幅 2) で上限に達する
                    guard image.width != 2 else {
                        throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(resetDate: resetDate, debugDescription: "limit"))
                    }
                    return samplePhotoEvaluationContent
                },
                onResult: { await collector.append(result: $0) }
            )
                == .quotaLimitReached(resetDate: resetDate)
        )
        #expect(await collector.results.map(\.order) == [1, 2])
        #expect(await collector.results.last?.errorKind == .quotaLimitReached)
        #expect(await collector.results.last?.quotaResetDate == resetDate)
    }

    @Test func dropsInFlightCallsWhenQuotaLimitIsReached() async {
        let photoIdentifiers = ["a", "b", "c"]
        let collector = ResultCollector()
        let clock = ContinuousClock()
        let start = clock.now
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 2),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { image, _ in
                    // 1 枚目 (幅 1) はすぐ上限に達し、2 枚目は返らないまま待つ
                    guard image.width != 1 else {
                        throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(debugDescription: "limit"))
                    }
                    await waitIgnoringCancellation(seconds: 5)
                    return samplePhotoEvaluationContent
                },
                onResult: { await collector.append(result: $0) }
            )
                == .quotaLimitReached(resetDate: nil)
        )
        #expect(await collector.results.map(\.order) == [1])
        // 進行中の 2 枚目の 5 秒を待たずに戻る。2 秒はテストの実行環境の遅れの見込み
        #expect(start.duration(to: clock.now) < .seconds(2))
    }

    @Test func doesNotStartAnotherPCCCallWhileDeliveringQuotaResult() async {
        let photoIdentifiers = ["a", "b"]
        let generateCount = CallCounter()
        let (delivered, deliveredContinuation) = AsyncStream.makeStream(of: Void.self)
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 2),
                loadImage: { identifier, _ in
                    // 2 枚目の画像は、1 枚目の上限の結果を渡し始めた後に読み終える
                    if identifier == "b" {
                        for await _ in delivered {
                            break
                        }
                    }
                    return try sampleImage(sampleIdentifier: identifier, longEdgePixels: identifier == "a" ? 1 : 2)
                },
                generate: { image, _ in
                    generateCount.increment()
                    guard image.width != 1 else {
                        throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(debugDescription: "limit"))
                    }
                    return samplePhotoEvaluationContent
                },
                onResult: { result in
                    guard result.errorKind == .quotaLimitReached else {
                        return
                    }
                    deliveredContinuation.yield()
                    // 結果を渡す処理が長くかかる間に、2 枚目が PCC を呼び始めないことを確かめる
                    try? await Task.sleep(for: .milliseconds(300))
                }
            )
                == .quotaLimitReached(resetDate: nil)
        )
        #expect(generateCount.count == 1)
    }

    @Test func recordsImageLoadFailureWithoutCallingPCC() async {
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: ["a"],
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: { _, _ in throw PhotoImageLoadingError.dataUnavailable(errorDomain: "PHPhotosErrorDomain", errorCode: 3164) },
                generate: { _, _ in
                    Issue.record("画像を読めない時に PCC を呼んだ")
                    return samplePhotoEvaluationContent
                },
                onResult: { await collector.append(result: $0) }
            )
                == .finished
        )
        #expect(await collector.results.first?.errorKind == .imageLoadFailed)
        #expect(await collector.results.first?.responseSeconds == nil)
        #expect(await collector.results.first?.errorDescription?.contains("3164") == true)
    }

    @Test func recordsTimedOutNetworkFailureRefusedAndOtherErrorKinds() async {
        /// PCC が出力を作れなかった場合を作るエラー
        struct GenerationFailed: Error {}
        let photoIdentifiers = ["a", "b", "c", "d", "e"]
        var tuning = tuning(concurrentRequestCount: 1)
        tuning.requestTimeoutSeconds = 1
        let collector = ResultCollector()
        #expect(
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning,
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { image, _ in
                    switch image.width {
                    case 1:
                        await waitIgnoringCancellation(seconds: 3)
                        return samplePhotoEvaluationContent
                    case 2:
                        throw PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline"))
                    case 3:
                        throw LanguageModelError.guardrailViolation(.init(debugDescription: "guardrail"))
                    case 4:
                        throw LanguageModelError.refusal(.init(explanation: "refused", debugDescription: "refusal"))
                    default:
                        throw GenerationFailed()
                    }
                },
                onResult: { await collector.append(result: $0) }
            )
                == .finished
        )
        let results = await collector.results
        #expect(results.map(\.errorKind) == [.timedOut, .networkFailure, .guardrailViolation, .refusal, .other])
        #expect(results.map(\.errorDescription) == [nil, "offline", "guardrail", "refusal", "GenerationFailed()"])
        #expect(results.allSatisfy { $0.evaluation == nil && $0.quotaResetDate == nil })
    }

    @Test func returnsCancelledWhenCallerCancels() async {
        let photoIdentifiers = ["a", "b", "c"]
        let collector = ResultCollector()
        let task = Task {
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { _, _ in
                    await waitIgnoringCancellation(seconds: 5)
                    return samplePhotoEvaluationContent
                },
                onResult: { await collector.append(result: $0) }
            )
        }
        task.cancel()
        #expect(await task.value == .cancelled)
        #expect(await collector.results.isEmpty)
    }

    /// 上限に達した後に呼び出した側がやめた時は、やめられたこと (cancelled) ではなく上限に達したこと (quotaLimitReached) を返す
    @Test func returnsQuotaLimitWhenCallerCancelsAfterQuotaLimit() async {
        let photoIdentifiers = ["a"]
        let resetDate = Date(timeIntervalSince1970: 1_800_000_000)
        let task = Task {
            await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning(concurrentRequestCount: 1),
                loadImage: loadImage(photoIdentifiers: photoIdentifiers),
                generate: { _, _ in
                    throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(resetDate: resetDate, debugDescription: "limit"))
                },
                onResult: { result in
                    // 上限の結果を受け取った後に、呼び出した側がやめる (onResult は measurePCC を進めるタスクの上で呼ばれる)
                    if result.errorKind == .quotaLimitReached {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
            )
        }
        #expect(await task.value == .quotaLimitReached(resetDate: resetDate))
        #expect(task.isCancelled)
    }

    @Test func exportedJSONContainsNoPhotoLibraryIdentifiers() async throws {
        // 写真ライブラリの識別子の形 (<UUID>/L0/001) に、見つけやすい印を入れたもの
        let photoIdentifiers = ["IDENTIFIER-MARK-SUCCEEDED/L0/001", "IDENTIFIER-MARK-LOAD-FAILED/L0/001", "IDENTIFIER-MARK-PCC-FAILED/L0/001"]
        /// 説明に写真の識別子を含むエラー (写真ライブラリが識別子入りの説明を返した場合を作る)
        struct ErrorMentioningIdentifier: Error, CustomStringConvertible {
            /// 説明に入れる写真の識別子
            let identifier: String
            /// 写真の識別子を含む説明
            var description: String { "failed to load \(identifier)" }
        }
        let collector = ResultCollector()
        _ = await measurePCC(
            photoIdentifiers: photoIdentifiers,
            tuning: tuning(concurrentRequestCount: 1),
            loadImage: { identifier, longEdgePixels in
                guard !identifier.contains("LOAD-FAILED") else {
                    throw ErrorMentioningIdentifier(identifier: identifier)
                }
                return try sampleImage(sampleIdentifier: identifier, longEdgePixels: identifier.contains("PCC-FAILED") ? 3 : 1)
            },
            generate: { image, _ in
                guard image.width != 3 else {
                    throw PrivateCloudComputeLanguageModel.Error.serviceUnavailable(.init(debugDescription: "busy"))
                }
                return samplePhotoEvaluationContent
            },
            onResult: { await collector.append(result: $0) }
        )
        let json = try #require(
            String(
                data: try pccMeasurementJSON(
                    record: PCCMeasurementRecord(
                        startedAt: Date(timeIntervalSince1970: 1_767_225_600),
                        usesSamplePhotos: false,
                        usesSampleEvaluation: false,
                        tuning: .standard,
                        deviceModel: "iPhone17,1",
                        osVersion: "27.0",
                        results: await collector.results
                    )
                ),
                encoding: .utf8
            )
        )
        #expect(json.contains("imageLoadFailed"))
        #expect(json.contains("serviceUnavailable"))
        #expect(!json.contains("IDENTIFIER-MARK"))
    }

    /// 書き出す JSON に、PCC が返した評価の中身 (点数・賞の名前・講評) と PCC の失敗の説明が入らず、
    /// 順番・応答の秒数・失敗の種類・上限が解ける時刻と、画像を読めなかった時の説明だけが入る
    @Test func exportedJSONContainsNoEvaluationContentOrPCCErrorDescriptions() throws {
        // 賞の名前・講評・説明に、JSON の中で見つけやすい印を入れる (点数は数で印にできないため、results の各要素の項目の名前の組で確かめる)
        let exportedJSONData = try pccMeasurementJSON(
            record: PCCMeasurementRecord(
                startedAt: Date(timeIntervalSince1970: 1_767_225_600),
                usesSamplePhotos: false,
                usesSampleEvaluation: false,
                tuning: .standard,
                deviceModel: "iPhone17,1",
                osVersion: "27.0",
                results: [
                    PCCMeasurementPhotoResult(
                        order: 1,
                        responseSeconds: 2.5,
                        errorKind: nil,
                        errorDescription: nil,
                        quotaResetDate: nil,
                        evaluation: PhotoEvaluationContent(score: 37, awardTitle: "AWARD-MARK", comment: "COMMENT-MARK")
                    ),
                    PCCMeasurementPhotoResult(
                        order: 2,
                        responseSeconds: nil,
                        errorKind: .imageLoadFailed,
                        errorDescription: "LOAD-DESCRIPTION-MARK",
                        quotaResetDate: nil,
                        evaluation: nil
                    ),
                    PCCMeasurementPhotoResult(
                        order: 3,
                        responseSeconds: 1.5,
                        errorKind: .networkFailure,
                        errorDescription: "NETWORK-DESCRIPTION-MARK",
                        quotaResetDate: nil,
                        evaluation: nil
                    ),
                    PCCMeasurementPhotoResult(
                        order: 4,
                        responseSeconds: 1.5,
                        errorKind: .serviceUnavailable,
                        errorDescription: "SERVICE-DESCRIPTION-MARK",
                        quotaResetDate: nil,
                        evaluation: nil
                    ),
                    PCCMeasurementPhotoResult(order: 5, responseSeconds: 1.5, errorKind: .other, errorDescription: "OTHER-DESCRIPTION-MARK", quotaResetDate: nil, evaluation: nil),
                    PCCMeasurementPhotoResult(order: 6, responseSeconds: 1.5, errorKind: .quotaLimitReached, errorDescription: nil, quotaResetDate: Date(timeIntervalSince1970: 1_800_000_000), evaluation: nil),
                    PCCMeasurementPhotoResult(
                        order: 7,
                        responseSeconds: 1.5,
                        errorKind: .guardrailViolation,
                        errorDescription: "GUARDRAIL-DESCRIPTION-MARK",
                        quotaResetDate: nil,
                        evaluation: nil
                    ),
                    PCCMeasurementPhotoResult(
                        order: 8,
                        responseSeconds: 1.5,
                        errorKind: .refusal,
                        errorDescription: "REFUSAL-DESCRIPTION-MARK",
                        quotaResetDate: nil,
                        evaluation: nil
                    ),
                ]
            )
        )
        let json = try #require(String(data: exportedJSONData, encoding: .utf8))
        for mark in ["AWARD-MARK", "COMMENT-MARK", "NETWORK-DESCRIPTION-MARK", "SERVICE-DESCRIPTION-MARK", "OTHER-DESCRIPTION-MARK", "GUARDRAIL-DESCRIPTION-MARK", "REFUSAL-DESCRIPTION-MARK"] {
            #expect(!json.contains(mark), "\(mark) が JSON に入っている")
        }
        let exportedJSONObject = try #require(try JSONSerialization.jsonObject(with: exportedJSONData) as? [String: Any])
        #expect(Set(exportedJSONObject.keys) == ["startedAt", "usesSamplePhotos", "usesSampleEvaluation", "tuning", "deviceModel", "osVersion", "results"])
        #expect(exportedJSONObject["startedAt"] as? String == "2026-01-01T00:00:00Z")
        #expect(exportedJSONObject["deviceModel"] as? String == "iPhone17,1")
        let results = try #require(exportedJSONObject["results"] as? [[String: Any]])
        #expect(
            results.map { Set($0.keys) } == [
                ["order", "responseSeconds"],
                ["order", "errorKind", "errorDescription"],
                ["order", "responseSeconds", "errorKind"],
                ["order", "responseSeconds", "errorKind"],
                ["order", "responseSeconds", "errorKind"],
                ["order", "responseSeconds", "errorKind", "quotaResetDate"],
                ["order", "responseSeconds", "errorKind"],
                ["order", "responseSeconds", "errorKind"],
            ]
        )
        #expect(results.map { $0["order"] as? Int } == [1, 2, 3, 4, 5, 6, 7, 8])
        #expect(results.map { $0["errorKind"] as? String } == [nil, "imageLoadFailed", "networkFailure", "serviceUnavailable", "other", "quotaLimitReached", "guardrailViolation", "refusal"])
        #expect(results[0]["responseSeconds"] as? Double == 2.5)
        #expect(results[1]["errorDescription"] as? String == "LOAD-DESCRIPTION-MARK")
        #expect(results[5]["quotaResetDate"] as? String == "2027-01-15T08:00:00Z")
    }

    @Test func sampleImageTreatsNonPositiveLongEdgeAsOne() throws {
        let image = try sampleImage(sampleIdentifier: "sample-1", longEdgePixels: 0)
        #expect((image.width, image.height) == (1, 1))
        #expect(try sampleImage(sampleIdentifier: "sample-1", longEdgePixels: -5).width == 1)
    }

    @Test func samplePhotoIdentifiersHaveRequestedCount() {
        #expect(samplePhotoIdentifiers(count: 3) == ["sample-1", "sample-2", "sample-3"])
        #expect(samplePhotoIdentifiers(count: 0).isEmpty)
        #expect(samplePhotoIdentifiers(count: -1).isEmpty)
    }
}

/// measurePCC が渡す結果を、渡された順にためる
actor ResultCollector {
    /// 渡された結果
    private(set) var results: [PCCMeasurementPhotoResult] = []

    /// result をためる
    func append(result: PCCMeasurementPhotoResult) {
        results.append(result)
    }
}

/// 同時に進んでいる呼び出しの数と、その最大を数える
actor InFlightCounter {
    /// 今進んでいる呼び出しの数
    private var inFlight = 0
    /// これまでの inFlight の最大
    private(set) var maxInFlight = 0

    /// 呼び出しが始まったことを数える
    func enter() {
        inFlight += 1
        maxInFlight = max(maxInFlight, inFlight)
    }

    /// 呼び出しが終わったことを数える
    func leave() {
        inFlight -= 1
    }
}
