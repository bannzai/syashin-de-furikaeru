import Foundation

/// PCC が候補の写真 1 枚の中身を見て返した評価。端末内のファイルに、年ごとの一覧 (YearEvaluations) で保存する
nonisolated struct PhotoEvaluation: Codable, Equatable, Sendable {
    /// 写真ライブラリがその写真に付けている識別子 (PHAsset.localIdentifier)。写真そのものは保存しない
    let assetLocalIdentifier: String
    /// 今年の 1 枚としての点数 (0〜100)。ハイライトを選ぶ順序にだけ使い、画面には出さない
    let score: Int
    /// 賞の名前 (例: 今年いちばんの寄り道で賞)
    let awardTitle: String
    /// 講評 (なぜ今年の 1 枚か)
    let comment: String
    /// 評価が返った時刻
    let evaluatedAt: Date
}

/// 1 年分の評価の一覧。保存するファイル 1 つがこの型 1 つ
nonisolated struct YearEvaluations: Codable, Equatable, Sendable {
    /// 振り返る年 (例: 2026)
    let year: Int
    /// その年の候補のうち、PCC から評価が返ったもの。評価に失敗した写真は入れない
    var evaluations: [PhotoEvaluation]
}

/// evaluations から、点数の高い順に highlightCount 枚までを取ってハイライトにする。点数が同じ写真は、先に評価が返った方を先にする。
/// ハイライトは保存せず、画面に出すたびにこの関数で作る (枚数を変えても PCC を呼び直さないため)
nonisolated func highlights(evaluations: [PhotoEvaluation], highlightCount: Int) -> [PhotoEvaluation] {
    Array(
        evaluations
            .sorted { ($0.score, $1.evaluatedAt) > ($1.score, $0.evaluatedAt) }
            .prefix(max(highlightCount, 0))
    )
}
