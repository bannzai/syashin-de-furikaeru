import CoreGraphics
import Foundation
import Vision

/// image の写りの点 (CalculateImageAestheticsScoresRequest) と画像の特徴の数値 (GenerateImageFeaturePrintRequest) を、端末の中の Vision で求めて返す。
/// 結果は返り値にだけ置き、端末に保存せず端末の外へ送らない。Vision が失敗した時はエラーを投げる
nonisolated func analyzePhotoContent(image: CGImage) async throws -> PhotoContentAnalysis {
    async let aesthetics = CalculateImageAestheticsScoresRequest().perform(on: image)
    async let featurePrint = GenerateImageFeaturePrintRequest().perform(on: image)
    return try await PhotoContentAnalysis(
        overallScore: Double(aesthetics.overallScore),
        isUtility: aesthetics.isUtility,
        featurePrint: featurePrintValues(data: featurePrint.data, elementType: featurePrint.elementType)
    )
}

/// 写真ライブラリの assetLocalIdentifier の写真を長辺 longEdgePixels で読み、analyzePhotoContent で見た中身を返す。memory に覚えていればそれを返し、無ければ見て memory に覚える。
/// 読めない・見られない時は nil (memory には覚えない)
nonisolated func photoContentAnalysis(
    assetLocalIdentifier: String,
    longEdgePixels: Int,
    memory: PhotoMemory<PhotoContentAnalysis>
) async -> PhotoContentAnalysis? {
    try? await memory.value(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels) {
        try await analyzePhotoContent(image: try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1))
    }
}

/// Vision の FeaturePrintObservation の data (要素の型は elementType) を、Float の並びにして返す。data の長さが要素の大きさで割り切れない時は、割り切れる所までを返す。知らない要素の型は空の並びを返す
nonisolated func featurePrintValues(data: Data, elementType: ElementType) -> [Float] {
    switch elementType {
    case .float:
        data.withUnsafeBytes { bytes in (0..<bytes.count / MemoryLayout<Float>.size).map { bytes.loadUnaligned(fromByteOffset: $0 * MemoryLayout<Float>.size, as: Float.self) } }
    case .double:
        data.withUnsafeBytes { bytes in
            (0..<bytes.count / MemoryLayout<Double>.size).map { Float(bytes.loadUnaligned(fromByteOffset: $0 * MemoryLayout<Double>.size, as: Double.self)) }
        }
    // 今後 Vision に足される要素の型は読み方が分からないため、空の並びにする (featurePrintDistance がほかの写真と似ていないとみなし、似た写真としてまとめない)
    @unknown default:
        []
    }
}

/// inputs の各要素に operation を、同時に concurrentCount 個 (1 未満は 1) まで並べて実行し、結果を inputs の順に返す。
/// 取り消された時は、まだ始めていない要素を始めず (呼ぶ前に取り消されていれば 1 つも始めない)、終えた要素の結果だけを inputs の順に返す
nonisolated func concurrentlyMapped<Input: Sendable, Output: Sendable>(
    inputs: [Input],
    concurrentCount: Int,
    operation: @escaping @Sendable (Input) async -> Output
) async -> [Output] {
    var outputs = [Output?](repeating: nil, count: inputs.count)
    await withTaskGroup(of: (Int, Output).self) { group in
        var nextIndex = 0
        while nextIndex < min(max(concurrentCount, 1), inputs.count), !Task.isCancelled {
            group.addTask { [nextIndex] in (nextIndex, await operation(inputs[nextIndex])) }
            nextIndex += 1
        }
        while let (index, output) = await group.next() {
            outputs[index] = output
            if nextIndex < inputs.count, !Task.isCancelled {
                group.addTask { [nextIndex] in (nextIndex, await operation(inputs[nextIndex])) }
                nextIndex += 1
            }
        }
    }
    return outputs.compactMap { $0 }
}

/// assetLocalIdentifiers の写真の中身を analyze で見て、見られた写真の結果を識別子ごとに返す。同時に見るのは concurrentCount 枚 (1 未満は 1) まで。
/// analyze が nil を返した写真 (読めない・Vision が失敗した) は入れない。取り消された時は、それまでに見た写真の結果を返す
nonisolated func loadPhotoContentAnalyses(
    assetLocalIdentifiers: [String],
    concurrentCount: Int,
    analyze: @escaping @Sendable (String) async -> PhotoContentAnalysis?
) async -> [String: PhotoContentAnalysis] {
    Dictionary(
        await concurrentlyMapped(inputs: assetLocalIdentifiers, concurrentCount: concurrentCount) { assetLocalIdentifier in
            await analyze(assetLocalIdentifier).map { (assetLocalIdentifier, $0) }
        }
        .compactMap { $0 }
    ) { first, _ in first }
}

/// photos から year 年の候補を選んで返す。撮影日時の情報で中身を見る写真を絞り (contentScanPhotoAssetLocalIdentifiers)、analyze で中身を見て、selectCandidates で選ぶ。
/// 中身を見る大きさ・枚数・同時に見る数は tuning の値。analyze は本物は RecapSources.live の analyzePhoto (写真を読んで analyzePhotoContent で見る)、見本とテストでは決まった結果を返す処理を渡す。
/// recorder があれば、中身を見る段 (contentScan) と選ぶ段 (candidateSelection) の時刻を記録する。
/// @concurrent: 似た写真の距離の計算は重い同期の処理で、呼んだ側 (振り返りを開く画面、MainActor) で動くと読み込みの表示と操作が止まるため、呼んだ側の外で動かす
@concurrent nonisolated func loadRecapCandidates(
    photos: [LibraryPhoto],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    analyze: @escaping @Sendable (String, Int) async -> PhotoContentAnalysis?,
    recorder: RecapTimingRecorder?
) async -> [String] {
    let analyses = await measured(recorder: recorder, stage: .contentScan) {
        await loadPhotoContentAnalyses(
            assetLocalIdentifiers: contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning, year: year, calendar: calendar),
            concurrentCount: tuning.concurrentScanCount
        ) { await analyze($0, tuning.contentScanLongEdgePixels) }
    }
    return await measured(recorder: recorder, stage: .candidateSelection) {
        selectCandidates(photos: photos, analyses: analyses, tuning: tuning, year: year, calendar: calendar)
    }
}

/// 写真ごと・読んだ画像の長辺ごとに求めた値を、端末のメモリにだけ覚える (端末に保存せず、端末の外へ送らない)。
/// 覚えた値は、この置き場を持つ所が捨てるまで残る
actor PhotoMemory<Value: Sendable> {
    /// 求められた値。キーは "長辺のピクセル数/識別子"
    private var values: [String: Value] = [:]

    /// assetLocalIdentifier の写真を長辺 longEdgePixels で読んで求めた値を、覚えていればそれを返し、覚えていなければ load で求めて覚える。
    /// load が投げた時は覚えずにそのエラーを投げる (次に頼まれた時に求め直すため)。同じ写真を同時に頼まれた時は、それぞれが load で求める。
    /// load はこの actor の外で動かし、違う写真の load どうしは同時に動く
    func value(
        assetLocalIdentifier: String,
        longEdgePixels: Int,
        load: @Sendable (String, Int) async throws -> Value
    ) async throws -> Value {
        let key = "\(longEdgePixels)/\(assetLocalIdentifier)"
        if let known = values[key] {
            return known
        }
        let value = try await loadOutsideActor(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels, load: load)
        values[key] = value
        return value
    }
}

/// load(assetLocalIdentifier, longEdgePixels) を呼んだ側の actor の外で呼び、その結果を返す。
/// 呼んだ側の actor の外にするのは、SWIFT_APPROACHABLE_CONCURRENCY で nonisolated の async 関数 (loadPhotoImage・analyzePhotoContent) は呼んだ側の actor で動き、
/// PhotoMemory の中で呼ぶと画像の縮小と Vision の計算が 1 枚ずつしか進まないため
@concurrent nonisolated private func loadOutsideActor<Value: Sendable>(
    assetLocalIdentifier: String,
    longEdgePixels: Int,
    load: @Sendable (String, Int) async throws -> Value
) async throws -> Value {
    try await load(assetLocalIdentifier, longEdgePixels)
}
