import CoreGraphics
import Foundation

/// PCC の実測で、写真 1 枚の評価が得られなかった理由の種類。JSON に書き出す値なので、生の値を変えない
nonisolated enum PCCMeasurementErrorKind: String, Codable, Sendable {
    /// 写真ライブラリから画像を読めなかった (PCC を呼んでいない)
    case imageLoadFailed
    /// PCC の利用の上限に達した
    case quotaLimitReached
    /// 打ち切りの秒数のうちに PCC から評価が返らなかった
    case timedOut
    /// PCC と通信できなかった
    case networkFailure
    /// PCC が受け付けなかった
    case serviceUnavailable
    /// 写真か評価の文が、モデルの安全のための制限に当たった
    case guardrailViolation
    /// モデルが評価を断った
    case refusal
    /// ほかの理由
    case other
}

/// PCC の実測での、写真 1 枚分の結果。写真そのものと写真ライブラリの識別子は持たない。
/// JSON に書き出すのは encode(to:) が書く項目だけで、PCC が返した評価の中身と PCC の失敗の説明は書き出さない
nonisolated struct PCCMeasurementPhotoResult: Encodable, Equatable, Sendable {
    /// 候補の中での順番 (1 から。撮影日時の新しい順)
    let order: Int
    /// PCC の呼び出しにかかった秒数 (画像を読む時間を含めない)。画像を読めずに PCC を呼ばなかった時は nil
    let responseSeconds: Double?
    /// 評価が得られなかった理由の種類。評価が得られた時は nil
    let errorKind: PCCMeasurementErrorKind?
    /// 評価が得られなかった理由の説明。評価が得られた時と、説明が無い時は nil
    let errorDescription: String?
    /// PCC の利用の上限に達した時に、PCC が返した上限が解ける時刻。上限の結果でない時と、PCC が返さなかった時は nil
    let quotaResetDate: Date?
    /// PCC が返した評価の中身。評価が得られなかった時は nil
    let evaluation: PhotoEvaluationContent?

    /// JSON に書き出す項目
    private enum CodingKeys: String, CodingKey {
        case order
        case responseSeconds
        case errorKind
        case errorDescription
        case quotaResetDate
    }

    /// 順番・応答の秒数・失敗の種類・上限が解ける時刻を書き、評価の中身 (evaluation) は書かない。評価が得られたかは errorKind が無いことで分かる。
    /// 失敗の説明は、写真ライブラリから画像を読めなかった時 (写真ライブラリが返したエラーの domain と code だけ) にだけ書く。
    /// PCC の失敗の説明は、PCC (Foundation Models) が作る文か generate が投げたエラーの文で、写真の内容に触れる文が入らないことを確かめられないため書かない
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(order, forKey: .order)
        try container.encodeIfPresent(responseSeconds, forKey: .responseSeconds)
        try container.encodeIfPresent(errorKind, forKey: .errorKind)
        if errorKind == .imageLoadFailed {
            try container.encodeIfPresent(errorDescription, forKey: .errorDescription)
        }
        try container.encodeIfPresent(quotaResetDate, forKey: .quotaResetDate)
    }
}

/// PCC の実測 1 回分の記録。開発者メニューから JSON で書き出し、documents/measurements/ に置く (公開のリポジトリに置くため、書き出す項目は PCCMeasurementPhotoResult の encode(to:) が絞る)
nonisolated struct PCCMeasurementRecord: Encodable, Equatable, Sendable {
    /// 実測を始めた時刻
    let startedAt: Date
    /// 写真ライブラリの代わりに見本の画像を使ったか
    let usesSamplePhotos: Bool
    /// PCC を呼ばずに見本の評価を返したか (true の記録は PCC の実測の結果として扱わない)
    let usesSampleEvaluation: Bool
    /// 実測に使った調整する値
    let tuning: RecapTuning
    /// 端末の機種の識別子 (例: iPhone17,1)
    let deviceModel: String
    /// 端末の OS の版 (例: 27.0)
    let osVersion: String
    /// 写真 1 枚ごとの結果。順番 (order) の小さい順
    let results: [PCCMeasurementPhotoResult]
}

/// PCC の実測の集計
nonisolated struct PCCMeasurementSummary: Equatable, Sendable {
    /// 評価が得られた枚数
    let succeededCount: Int
    /// 評価が得られなかった枚数
    let failedCount: Int
    /// 評価が得られた呼び出しの応答時間の中央値 (秒)。評価が 1 枚も得られていない時は nil
    let medianResponseSeconds: Double?
    /// 評価が得られた呼び出しの応答時間の最大 (秒)。評価が 1 枚も得られていない時は nil
    let maxResponseSeconds: Double?
}

/// PCC の実測がどう終わったか
nonisolated enum PCCMeasurementEnd: Equatable, Sendable {
    /// 候補をすべて PCC に渡し終えた
    case finished
    /// PCC の利用の上限に達したため、残りの候補を渡さずに止めた。resetDate は上限が解ける時刻 (PCC が返さない時は nil)
    case quotaLimitReached(resetDate: Date?)
    /// 途中でやめた
    case cancelled
}

/// results を集計する。応答時間の中央値と最大は、評価が得られた呼び出しだけで出す
/// (判定基準の「1 枚 10 秒以内」は評価が得られた写真の時間で、打ち切った呼び出しは打ち切りの秒数に張り付くため)
nonisolated func summarize(results: [PCCMeasurementPhotoResult]) -> PCCMeasurementSummary {
    let succeededResponseSeconds = results.filter { $0.evaluation != nil }.compactMap(\.responseSeconds).sorted()
    return PCCMeasurementSummary(
        succeededCount: results.filter { $0.evaluation != nil }.count,
        failedCount: results.filter { $0.evaluation == nil }.count,
        medianResponseSeconds: median(sortedValues: succeededResponseSeconds),
        maxResponseSeconds: succeededResponseSeconds.last
    )
}

/// 小さい順に並んだ sortedValues の中央値を返す。数が偶数の時は真ん中の 2 つの平均。空の時は nil
nonisolated func median(sortedValues: [Double]) -> Double? {
    guard !sortedValues.isEmpty else {
        return nil
    }
    let middle = sortedValues.count / 2
    return sortedValues.count.isMultiple(of: 2) ? (sortedValues[middle - 1] + sortedValues[middle]) / 2 : sortedValues[middle]
}

/// photoIdentifiers (写真ライブラリの識別子。撮影日時の新しい順) の写真を順に読み、tuning の値で PCC に評価させ、1 枚ごとの結果を onResult に渡す。
/// 同時に評価させるのは tuning.concurrentRequestCount 枚まで (1 未満の値は 1 として扱う。0 では 1 枚も評価できず実測にならないため)。
/// loadImage は識別子と長辺のピクセル数から画像を読む処理 (本物は loadPhotoImage(localIdentifier:longEdgePixels:))、
/// generate は画像と指示文から評価の中身を返す処理 (本物は generatePhotoEvaluationWithPrivateCloudCompute(image:instructions:))。
/// PCC の利用の上限に達したら、進行中の呼び出しをやめ (やめた呼び出しは結果に入れない)、残りを渡さずに quotaLimitReached を返す。
/// 呼び出した側がやめた時も、進行中の呼び出しを結果に入れずに cancelled を返す。
/// 画像を読めなかった時の説明には写真ライブラリが返したエラーの domain と code だけを書き、識別子を含め得る文を書かない
nonisolated func measurePCC(
    photoIdentifiers: [String],
    tuning: RecapTuning,
    loadImage: @escaping @Sendable (String, Int) async throws -> CGImage,
    generate: @escaping @Sendable (CGImage, String) async throws -> PhotoEvaluationContent,
    onResult: @escaping @Sendable (PCCMeasurementPhotoResult) async -> Void
) async -> PCCMeasurementEnd {
    await withTaskGroup(of: PCCMeasurementPhotoResult?.self) { group in
        var nextIndex = 0
        var end = PCCMeasurementEnd.finished
        /// まだ渡していない候補のうち、いちばん前の 1 枚を評価させる子のタスクを足す。渡し終えていれば何もしない
        func addNextTask() {
            guard nextIndex < photoIdentifiers.count else {
                return
            }
            let order = nextIndex + 1
            let photoIdentifier = photoIdentifiers[nextIndex]
            nextIndex += 1
            group.addTask {
                await measurePhoto(order: order, photoIdentifier: photoIdentifier, tuning: tuning, loadImage: loadImage, generate: generate)
            }
        }
        for _ in 0..<max(tuning.concurrentRequestCount, 1) {
            addNextTask()
        }
        while let result = await group.next() {
            guard end == .finished else {
                continue
            }
            if Task.isCancelled {
                end = .cancelled
                group.cancelAll()
                continue
            }
            guard let result else {
                continue
            }
            if result.errorKind == .quotaLimitReached {
                // 結果を渡す処理を待つ間に、進行中のほかの写真が PCC を呼び始めないよう、渡す前にやめる
                end = .quotaLimitReached(resetDate: result.quotaResetDate)
                group.cancelAll()
                await onResult(result)
                continue
            }
            await onResult(result)
            addNextTask()
        }
        return Task.isCancelled && end == .finished ? .cancelled : end
    }
}

/// photoIdentifier の写真 1 枚を読み、PCC に評価させた結果を返す。呼び出した側がやめた時は nil (結果に入れない)
nonisolated func measurePhoto(
    order: Int,
    photoIdentifier: String,
    tuning: RecapTuning,
    loadImage: @escaping @Sendable (String, Int) async throws -> CGImage,
    generate: @escaping @Sendable (CGImage, String) async throws -> PhotoEvaluationContent
) async -> PCCMeasurementPhotoResult? {
    let image: CGImage
    do {
        image = try await loadImage(photoIdentifier, tuning.imageLongEdgePixels)
    } catch is CancellationError {
        return nil
    } catch {
        return PCCMeasurementPhotoResult(
            order: order,
            responseSeconds: nil,
            errorKind: .imageLoadFailed,
            errorDescription: (error as? PhotoImageLoadingError).map { String(describing: $0) },
            quotaResetDate: nil,
            evaluation: nil
        )
    }
    let clock = ContinuousClock()
    let start = clock.now
    let outcome = await evaluatePhoto(image: image, tuning: tuning, generate: generate)
    let responseSeconds = start.duration(to: clock.now) / .seconds(1)
    switch outcome {
    case .success(let evaluation):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: nil, errorDescription: nil, quotaResetDate: nil, evaluation: evaluation)
    case .failure(.cancelled):
        return nil
    case .failure(.quotaLimitReached(let resetDate)):
        return PCCMeasurementPhotoResult(
            order: order,
            responseSeconds: responseSeconds,
            errorKind: .quotaLimitReached,
            errorDescription: nil,
            quotaResetDate: resetDate,
            evaluation: nil
        )
    case .failure(.timedOut):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .timedOut, errorDescription: nil, quotaResetDate: nil, evaluation: nil)
    case .failure(.networkFailure(let description)):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .networkFailure, errorDescription: description, quotaResetDate: nil, evaluation: nil)
    case .failure(.serviceUnavailable(let description)):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .serviceUnavailable, errorDescription: description, quotaResetDate: nil, evaluation: nil)
    case .failure(.guardrailViolation(let description)):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .guardrailViolation, errorDescription: description, quotaResetDate: nil, evaluation: nil)
    case .failure(.refusal(let description)):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .refusal, errorDescription: description, quotaResetDate: nil, evaluation: nil)
    case .failure(.other(let description)):
        return PCCMeasurementPhotoResult(order: order, responseSeconds: responseSeconds, errorKind: .other, errorDescription: description, quotaResetDate: nil, evaluation: nil)
    }
}

/// record を、documents/measurements/ に置く JSON にする (時刻は ISO 8601、キーは名前の順)
nonisolated func pccMeasurementJSON(record: PCCMeasurementRecord) throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(record)
}

/// 開発者メニューの「見本の評価」で、PCC を呼ばずに返す評価の中身
nonisolated let samplePhotoEvaluationContent = PhotoEvaluationContent(
    // 80: 0〜100 の真ん中より上で、ハイライトに入る見込みの点数として画面で見分けやすい値
    score: 80,
    awardTitle: "見本の賞",
    comment: "PCC を呼ばずに返した見本の講評です。画面の表示を確かめるために使います。"
)

/// 開発者メニューの「見本の写真」で、写真ライブラリの代わりに使う識別子を count 個返す (count が 0 以下なら空)。
/// 写真ライブラリの識別子ではないため、読むのは sampleImage(sampleIdentifier:longEdgePixels:) で行う
nonisolated func samplePhotoIdentifiers(count: Int) -> [String] {
    (0..<max(count, 0)).map { "sample-\($0 + 1)" }
}

/// 見本の写真の画像として、長辺が longEdgePixels (1 未満は 1) の横長 (4:3) の単色の画像を返す。色は sampleIdentifier ごとに変える
nonisolated func sampleImage(sampleIdentifier: String, longEdgePixels: Int) throws -> CGImage {
    let width = max(longEdgePixels, 1)
    // 4:3: iPhone のカメラの既定の縦横比
    let height = max(width * 3 / 4, 1)
    guard
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else {
        throw PhotoImageLoadingError.undecodable
    }
    // 識別子の文字のコードの合計から色相を決める: 同じ見本はいつも同じ色、隣の見本は違う色にするため
    let hue = CGFloat(sampleIdentifier.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 360) / 360
    context.setFillColor(CGColor(red: hue, green: 1 - hue, blue: 0.5, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    guard let image = context.makeImage() else {
        throw PhotoImageLoadingError.undecodable
    }
    return image
}
