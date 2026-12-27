import Foundation

/// PCC が候補の写真 1 枚の中身を見て返した評価。端末内のファイルに、年ごとの一覧 (YearEvaluations) で保存する
nonisolated struct PhotoEvaluation: Codable, Equatable, Sendable {
    /// 写真ライブラリがその写真に付けている識別子 (PHAsset.localIdentifier)。写真そのものは保存しない
    let assetLocalIdentifier: String
    /// 振り返る年の 1 枚としての点数 (0〜100)。ハイライトを選ぶ順序にだけ使い、画面には出さない
    let score: Int
    /// 賞の名前 (例: この 1 年でいちばんの寄り道で賞)
    let awardTitle: String
    /// 講評 (なぜ振り返る年の 1 枚か)
    let comment: String
    /// 評価が返った時刻
    let evaluatedAt: Date
    /// 写真を撮った日時。月ごとのハイライトに分けるために使う
    let capturedAt: Date
}

/// 1 年分の評価の一覧。保存するファイル 1 つがこの型 1 つ
nonisolated struct YearEvaluations: Codable, Equatable, Sendable {
    /// 振り返る年 (例: 2026)
    let year: Int
    /// その年の候補のうち、PCC から評価が返ったもの。評価に失敗した写真は入れない
    var evaluations: [PhotoEvaluation]
    /// その年の候補のうち、PCC が評価を断った (安全のための制限に当たったか、モデルが断った) 写真の、写真ライブラリの識別子。断られた順。
    /// 残りの候補に数えず、PCC に送り直さない (同じ写真と同じ指示をもう一度送っても断られるという仮説による。同じ写真を送り直した実測はしていない)。
    /// 断られた写真が無い時と、このプロパティを足す前の版が保存したファイルでは nil
    var refusedAssetLocalIdentifiers: [String]?
    /// 利用者が入れ替えた 1 年のハイライト (12 選) の、写真ライブラリの識別子の並び。
    /// 入れ替えた時に画面に出ていた並びをそのまま持つ (写真ライブラリから消えていた写真は入れない)。
    /// 入れ替えていない時は nil。出す時は、この並びを先頭にして、枚数に足りない分を評価の点数が高い順に足す。枚数を変えても値は消さない
    var selectedHighlightAssetLocalIdentifiers: [String]?
    /// PCC が書いた 1 年のひとこと。まだ書かせていない時は nil
    var yearComment: YearComment?
}

/// yearEvaluations の写真のうち、PCC の答えが出ていてもう評価を頼まない写真 (評価が返った写真と、評価を断られた写真) の、写真ライブラリの識別子
nonisolated func answeredAssetLocalIdentifiers(yearEvaluations: YearEvaluations) -> Set<String> {
    Set(yearEvaluations.evaluations.map(\.assetLocalIdentifier)).union(yearEvaluations.refusedAssetLocalIdentifiers ?? [])
}

/// PCC が 12 選の賞の名前と講評から書いた 1 年のひとこと。どの 12 選について書いたかを一緒に持つ
nonisolated struct YearComment: Codable, Equatable, Sendable {
    /// ひとことの文
    let text: String
    /// このひとことを書かせた時の 12 選の、写真ライブラリの識別子の並び
    let highlightAssetLocalIdentifiers: [String]
    /// PCC にこのひとことを頼んだ時刻。頼んだ後に評価し直された 12 選のひとことを、今のものとして出さないために持つ
    let requestedAt: Date
}

/// ハイライトに並べる順で lhs が rhs より前なら true。点数の高い順で、点数が同じ時は撮った日時の早い順、それも同じ時は識別子の順にする。
/// 評価し直しても変わらない値 (撮った日時・識別子) で決め、いつ作っても同じ順にする (順が変わると 1 年のひとことを毎回書かせ直すことになるため)
nonisolated func isHighlightOrdered(lhs: PhotoEvaluation, rhs: PhotoEvaluation) -> Bool {
    (-lhs.score, lhs.capturedAt, lhs.assetLocalIdentifier) < (-rhs.score, rhs.capturedAt, rhs.assetLocalIdentifier)
}

/// evaluations を calendar で数えた撮った月で分け、月ごとに点数の高い順 (isHighlightOrdered) に monthlyHighlightCount 枚まで取った、月ごとのハイライトを返す。
/// 返す配列は 1 月から 12 月の順の 12 個で、評価の無い月は空。13 番目以降の月を持つ暦の写真は入れない (振り返りは 12 か月で見せるため)。
/// 月ごとのハイライトは保存せず、画面に出すたびにこの関数で作る (枚数を変えても PCC を呼び直さないため)
nonisolated func monthlyHighlights(evaluations: [PhotoEvaluation], monthlyHighlightCount: Int, calendar: Calendar) -> [[PhotoEvaluation]] {
    let evaluationsByMonth = Dictionary(grouping: evaluations) { calendar.component(.month, from: $0.capturedAt) }
    return (1...12).map { month in
        Array((evaluationsByMonth[month] ?? []).sorted(by: isHighlightOrdered).prefix(max(monthlyHighlightCount, 0)))
    }
}

/// evaluations と、利用者が入れ替えた並び selectedAssetLocalIdentifiers (入れ替えていない時は nil) から、今の 1 年のハイライト (12 選) を返す。
/// (1) 入れ替えた並びから evaluations に無い写真を除き、(2) highlightCount 枚に足りなければ残りの評価を点数の高い順 (isHighlightOrdered) に後ろへ足し、
/// (3) 多ければ先頭から highlightCount 枚にする (documents/design/data-structure/2026-12-06.html の「6. 1 年のハイライト」)。
/// 写真ライブラリから消された写真を除くのは呼び出し側で、evaluations には写真ライブラリにある写真の評価だけを渡す
nonisolated func yearHighlights(evaluations: [PhotoEvaluation], selectedAssetLocalIdentifiers: [String]?, highlightCount: Int) -> [PhotoEvaluation] {
    let evaluationsByIdentifier = Dictionary(evaluations.map { ($0.assetLocalIdentifier, $0) }) { first, _ in first }
    var picked: [PhotoEvaluation] = []
    for identifier in selectedAssetLocalIdentifiers ?? [] where !picked.contains(where: { $0.assetLocalIdentifier == identifier }) {
        if let evaluation = evaluationsByIdentifier[identifier] {
            picked.append(evaluation)
        }
    }
    return Array(
        (picked + evaluations.filter { evaluation in !picked.contains { $0.assetLocalIdentifier == evaluation.assetLocalIdentifier } }.sorted(by: isHighlightOrdered))
            .prefix(max(highlightCount, 0))
    )
}

/// 保存した 1 年のひとこと yearComment を、今の 12 選 highlights と一緒に出してよいかを返す。
/// ひとことを書かせた時の並びが今の 12 選と同じ並びで、今の 12 選の評価がどれもひとことを頼んだ時刻より前に返っている時だけ true
/// (documents/design/data-structure/2026-12-06.html の「7. まとめの画像」)。yearComment が nil の時は false
nonisolated func isYearCommentCurrent(yearComment: YearComment?, highlights: [PhotoEvaluation]) -> Bool {
    guard let yearComment else { return false }
    return yearComment.highlightAssetLocalIdentifiers == highlights.map(\.assetLocalIdentifier)
        && highlights.allSatisfy { $0.evaluatedAt < yearComment.requestedAt }
}
