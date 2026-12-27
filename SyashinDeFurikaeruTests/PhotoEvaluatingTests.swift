import CoreGraphics
import Foundation
import FoundationModels
import Testing

@testable import SyashinDeFurikaeru

/// 写真 1 枚を評価する処理 (evaluatePhoto(image:tuning:generate:)) と、打ち切りの仕組み (firstResult(timeoutSeconds:operation:)) のテスト
struct PhotoEvaluatingTests {
    /// テストで評価させる画像
    private let image = try! sampleImage(sampleIdentifier: "test", longEdgePixels: 8)

    /// 打ち切りの秒数だけを変えた調整する値
    private func tuning(requestTimeoutSeconds: Int) -> RecapTuning {
        var tuning = RecapTuning.standard
        tuning.requestTimeoutSeconds = requestTimeoutSeconds
        return tuning
    }

    @Test func returnsGeneratedContentAndPassesInstructions() async {
        var tuning = tuning(requestTimeoutSeconds: 30)
        tuning.commentInstructions = "指示文のテスト"
        // 受け取った指示文を講評に入れて返し、指示文が渡ったことを返り値で確かめる
        #expect(
            await evaluatePhoto(image: image, tuning: tuning) { _, instructions in
                PhotoEvaluationContent(score: 73, awardTitle: "寄り道で賞", comment: instructions)
            }
                == .success(PhotoEvaluationContent(score: 73, awardTitle: "寄り道で賞", comment: "指示文のテスト"))
        )
    }

    @Test func returnsQuotaLimitReachedWithResetDate() async {
        let resetDate = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(resetDate: resetDate, debugDescription: "limit"))
            }
                == .failure(.quotaLimitReached(resetDate: resetDate))
        )
    }

    @Test func returnsQuotaLimitReachedWithoutResetDate() async {
        #expect(
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.quotaLimitReached(.init(debugDescription: "limit"))
            }
                == .failure(.quotaLimitReached(resetDate: nil))
        )
    }

    @Test func returnsTimedOutWithoutWaitingForGenerateThatIgnoresCancellation() async {
        let clock = ContinuousClock()
        let start = clock.now
        #expect(
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 1)) { _, _ in
                await waitIgnoringCancellation(seconds: 5)
                return PhotoEvaluationContent(score: 1, awardTitle: "遅すぎた賞", comment: "講評")
            }
                == .failure(.timedOut)
        )
        // 打ち切りの 1 秒に、テストの実行環境の遅れの見込み (2 秒) を足した線。generate の 5 秒を待てば超える
        #expect(start.duration(to: clock.now) < .seconds(3))
    }

    @Test func returnsNetworkFailureAndServiceUnavailableWithDescriptions() async {
        #expect(
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.networkFailure(.init(debugDescription: "offline"))
            }
                == .failure(.networkFailure(description: "offline"))
        )
        #expect(
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                throw PrivateCloudComputeLanguageModel.Error.serviceUnavailable(.init(debugDescription: "busy"))
            }
                == .failure(.serviceUnavailable(description: "busy"))
        )
    }

    /// PCC が評価を断った時の 2 種類は、ほかの理由と分けて返す
    @Test func returnsGuardrailViolationAndRefusalWithDescriptions() {
        #expect(
            photoEvaluationFailure(error: LanguageModelError.guardrailViolation(.init(debugDescription: "guardrail"))) == .guardrailViolation(description: "guardrail")
        )
        #expect(
            photoEvaluationFailure(error: LanguageModelError.refusal(.init(explanation: "refused", debugDescription: "refusal"))) == .refusal(description: "refusal")
        )
    }

    /// 同じ LanguageModelError でも、断られたのではないもの (時間切れ・呼び過ぎ) は、ほかの理由のままにする
    @Test(arguments: [
        LanguageModelError.timeout(.init(debugDescription: "timeout")),
        LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "rate")),
    ]) func returnsOtherForLanguageModelErrorsThatAreNotRefusals(error: LanguageModelError) {
        #expect(photoEvaluationFailure(error: error) == .other(description: String(describing: error)))
    }

    @Test func returnsCancelledWhenCallerCancels() async {
        let task = Task {
            await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                await waitIgnoringCancellation(seconds: 5)
                return PhotoEvaluationContent(score: 1, awardTitle: "賞", comment: "講評")
            }
        }
        task.cancel()
        #expect(await task.value == .failure(.cancelled))
    }

    @Test func doesNotCallGenerateWhenAlreadyCancelled() async {
        let generateCount = CallCounter()
        let task = Task {
            // 評価を始める前にやめる合図が届くように、やめる合図を待つ
            while !Task.isCancelled {
                await Task.yield()
            }
            return await evaluatePhoto(image: image, tuning: tuning(requestTimeoutSeconds: 30)) { _, _ in
                generateCount.increment()
                return PhotoEvaluationContent(score: 1, awardTitle: "賞", comment: "講評")
            }
        }
        task.cancel()
        #expect(await task.value == .failure(.cancelled))
        // やめなければ generate は 1 回呼ばれる。呼ばれたかを確かめる前に、裏で始まった呼び出しが数を足す時間を見込む
        try? await Task.sleep(for: .milliseconds(200))
        #expect(generateCount.count == 0)
    }

    @Test func firstResultReturnsOperationErrorAsIs() async {
        /// operation が投げるエラー
        struct OperationError: Error, Equatable {}
        await #expect(throws: OperationError()) {
            try await firstResult(timeoutSeconds: 30) { () async throws -> Int in throw OperationError() }
        }
    }
}

/// seconds 秒待つ。やめる合図に応じない (PCC が打ち切りに応じない場合を作るため)
@Sendable func waitIgnoringCancellation(seconds: Double) async {
    await withCheckedContinuation { continuation in
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            continuation.resume()
        }
    }
}
