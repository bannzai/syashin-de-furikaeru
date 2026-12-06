import Foundation
import Observation

/// 1 年のひとことを書かせる依頼を、同時に 1 回だけにする入れ物 (issue #28 の「やること」4 のページ 7)。
/// 振り返りの画面が 1 つ持ち、振り返りを開いた時と 12 選を入れ替えた時に requestIfNeeded を呼ぶ。書かせている間かどうかを画面に出すため Observable にする
@Observable
@MainActor
final class YearCommentRequester {
    /// ひとことを書かせているか
    private(set) var isRequesting = false

    /// current が返す今の 12 選と保存してあるひとことを見て、ひとことが今の 12 選のものでなければ requestYearComment で書かせて保存し、onSaved を呼ぶ。
    /// 前の呼び出しが終わる前に呼ばれた時は何もしない (同時に 1 回だけ)。書かせ終えた後は current をもう一度見て、その間に 12 選が変わっていればまた書かせる。
    /// current が nil を返した時 (振り返りを閉じた時)・12 選が空の時・書かせられなかった時・書かせた後も 12 選の並びが変わらない時は、そこで止める (ひとこと無しのままにする)。now はひとことを頼んだ時刻を返す
    func requestIfNeeded(
        year: Int,
        tuning: RecapTuning,
        store: YearEvaluationsStore,
        generateYearComment: @escaping @Sendable (String, String) async throws -> String,
        now: () -> Date,
        current: () async -> (highlights: [PhotoEvaluation], yearComment: YearComment?)?,
        onSaved: () async -> Void
    ) async {
        guard !isRequesting else { return }
        // 書かせ終えて確かめ直す間も true のままにする (その間の呼び出しが別に書かせ始めて、同時に 2 回にならないようにするため)
        isRequesting = true
        defer { isRequesting = false }
        // 書かせた 12 選の並び。書かせた後も同じ並びのまま当たらない時 (端末の時計が戻って、評価の時刻が頼んだ時刻より後になった等) に、同じ 12 選を書かせ続けないため
        var requestedAssetLocalIdentifiers: [String]?
        while let state = await current(), !state.highlights.isEmpty, !isYearCommentCurrent(yearComment: state.yearComment, highlights: state.highlights),
            state.highlights.map(\.assetLocalIdentifier) != requestedAssetLocalIdentifiers
        {
            requestedAssetLocalIdentifiers = state.highlights.map(\.assetLocalIdentifier)
            guard
                await requestYearComment(
                    highlights: state.highlights,
                    year: year,
                    tuning: tuning,
                    store: store,
                    requestedAt: now(),
                    generateYearComment: generateYearComment
                ) != nil
            else { return }
            await onSaved()
        }
    }
}
