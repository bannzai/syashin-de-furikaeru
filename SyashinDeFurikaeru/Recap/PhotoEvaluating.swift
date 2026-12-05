import CoreGraphics
import Foundation
import FoundationModels
import Synchronization

/// PCC が写真 1 枚を見て返した評価の中身 (点数・賞の名前・講評)。写真ライブラリの識別子と時刻を持たず、
/// 保存する評価 (PhotoEvaluation) と PCC の実測の記録 (PCCMeasurementRecord) の両方の材料になる
nonisolated struct PhotoEvaluationContent: Codable, Equatable, Sendable {
    /// 今年の 1 枚としての点数 (0〜100)
    let score: Int
    /// 賞の名前
    let awardTitle: String
    /// 講評
    let comment: String
}

/// 写真 1 枚の評価が得られなかった理由
nonisolated enum PhotoEvaluationFailure: Error, Equatable, Sendable {
    /// PCC の利用の上限に達した。resetDate は上限が解ける時刻 (PCC が返さない時は nil)
    case quotaLimitReached(resetDate: Date?)
    /// RecapTuning.requestTimeoutSeconds の秒数のうちに PCC から評価が返らなかった
    case timedOut
    /// PCC と通信できなかった。説明は PCC が返したもの
    case networkFailure(description: String)
    /// PCC が受け付けなかった。説明は PCC が返したもの
    case serviceUnavailable(description: String)
    /// 評価を待っている間に、呼び出した側がやめた
    case cancelled
    /// ほかの理由 (PCC が出力を作れなかった等)。説明は投げられたエラーのもの
    case other(description: String)
}

/// 写真 1 枚 (image) を、調整する値 (tuning) の指示文と打ち切りの秒数で評価させる。
/// generate は画像と指示文を受け取って評価の中身を返す処理で、本物は generatePhotoEvaluationWithPrivateCloudCompute(image:instructions:)、
/// テストと開発者メニューの「見本の評価」では決まった中身を返す処理を渡す。
/// generate が tuning.requestTimeoutSeconds 秒のうちに返らない時は、generate の終わりを待たずに timedOut を返す
/// (generate が打ち切りに応じるかは PCC の実装次第で、応じなくても次の写真へ進めるため)
nonisolated func evaluatePhoto(
    image: CGImage,
    tuning: RecapTuning,
    generate: @escaping @Sendable (CGImage, String) async throws -> PhotoEvaluationContent
) async -> Result<PhotoEvaluationContent, PhotoEvaluationFailure> {
    do {
        return .success(
            try await firstResult(timeoutSeconds: tuning.requestTimeoutSeconds) {
                try await generate(image, tuning.commentInstructions)
            }
        )
    } catch {
        return .failure(photoEvaluationFailure(error: error))
    }
}

/// evaluatePhoto(image:tuning:generate:) の中で投げられたエラーを、評価が得られなかった理由に分ける
nonisolated func photoEvaluationFailure(error: any Error) -> PhotoEvaluationFailure {
    switch error {
    case is PhotoEvaluationTimeoutError:
        return .timedOut
    case is CancellationError:
        return .cancelled
    case let error as PrivateCloudComputeLanguageModel.Error:
        switch error {
        case .quotaLimitReached(let quotaLimitReached):
            return .quotaLimitReached(resetDate: quotaLimitReached.resetDate)
        case .networkFailure(let networkFailure):
            return .networkFailure(description: networkFailure.debugDescription)
        case .serviceUnavailable(let serviceUnavailable):
            return .serviceUnavailable(description: serviceUnavailable.debugDescription)
        @unknown default:
            return .other(description: String(describing: error))
        }
    default:
        return .other(description: String(describing: error))
    }
}

/// firstResult(timeoutSeconds:operation:) が、決めた秒数のうちに処理が終わらなかった時に投げるエラー
nonisolated struct PhotoEvaluationTimeoutError: Error {}

/// operation の結果を返す。timeoutSeconds 秒のうちに終わらなければ PhotoEvaluationTimeoutError を、呼び出した側がやめた時は CancellationError を、
/// operation の終わりを待たずに投げる (operation にはやめる合図を送るが、応じるまで待たない)
nonisolated func firstResult<Value: Sendable>(
    timeoutSeconds: Int,
    operation: @escaping @Sendable () async throws -> Value
) async throws -> Value {
    let gate = FirstResultGate<Value>()
    let work = Task {
        do {
            gate.finish(result: .success(try await operation()))
        } catch {
            gate.finish(result: .failure(error))
        }
    }
    let timer = Task {
        try await Task.sleep(for: .seconds(timeoutSeconds))
        gate.finish(result: .failure(PhotoEvaluationTimeoutError()))
    }
    defer {
        work.cancel()
        timer.cancel()
    }
    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            gate.wait(continuation: continuation)
        }
    } onCancel: {
        gate.finish(result: .failure(CancellationError()))
    }
}

/// 先に届いた 1 つの結果だけを、待っている側に 1 回だけ渡す。結果が待つ側より先に届いた時は、待ち始めた時に渡す
nonisolated final class FirstResultGate<Value: Sendable>: Sendable {
    /// まだ何も無い・待っている側がいる・結果が決まった、のどれか
    private enum State {
        case empty
        case waiting(CheckedContinuation<Value, any Error>)
        case finished(Result<Value, any Error>)
    }

    /// 今の状態。結果を待つ側と結果を渡す側が別のスレッドから触るため、Mutex で守る
    private let state = Mutex<State>(.empty)

    /// 結果が決まったら continuation に渡す。既に決まっていればすぐ渡す
    func wait(continuation: CheckedContinuation<Value, any Error>) {
        let finishedResult: Result<Value, any Error>? = state.withLock { state in
            switch state {
            case .empty:
                state = .waiting(continuation)
                return nil
            case .finished(let result):
                return result
            case .waiting:
                preconditionFailure("FirstResultGate は 1 回だけ待つ")
            }
        }
        if let finishedResult {
            continuation.resume(with: finishedResult)
        }
    }

    /// result を結果に決める。既に決まっている時は何もしない (2 回目以降の結果は捨てる)
    func finish(result result: Result<Value, any Error>) {
        // 待っている側へ渡すのは、鍵を外した後 (withLock から戻った後) にする
        state.withLock { state -> CheckedContinuation<Value, any Error>? in
            switch state {
            case .empty:
                state = .finished(result)
                return nil
            case .waiting(let continuation):
                state = .finished(result)
                return continuation
            case .finished:
                return nil
            }
        }?
        .resume(with: result)
    }
}

/// PCC に書かせる評価の形。PCC の出力をこの形に絞るために使う
@Generable
nonisolated struct GeneratedPhotoEvaluation {
    /// 今年の 1 枚としての点数
    @Guide(description: "How memorable this photo is as one of the year's highlights, from 0 to 100", .range(0...100))
    var score: Int
    /// 賞の名前
    @Guide(description: "A short, playful award title that fits what is in the photo")
    var awardTitle: String
    /// 講評
    @Guide(description: "Why this photo is one of the year's highlights")
    var comment: String
}

/// image と instructions (指示文) を PCC (PrivateCloudComputeLanguageModel) に渡し、評価の中身を書かせて返す。
/// 写真の中身を評価する呼び出し先は PCC だけにする (.claude/rules/pcc-only-photo-evaluation.md)。PCC のエラーはそのまま投げる
nonisolated func generatePhotoEvaluationWithPrivateCloudCompute(image: CGImage, instructions: String) async throws -> PhotoEvaluationContent {
    let generated = try await LanguageModelSession(model: PrivateCloudComputeLanguageModel(), instructions: instructions)
        .respond(generating: GeneratedPhotoEvaluation.self) {
            "Evaluate this photo."
            Attachment(image)
        }
        .content
    return PhotoEvaluationContent(score: generated.score, awardTitle: generated.awardTitle, comment: generated.comment)
}
