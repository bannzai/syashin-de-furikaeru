import Foundation

/// 作りながら変えて確かめる値 (調整する値)。候補を絞る処理・PCC を呼ぶ処理・ハイライトを作る処理・振り返りの画面は、この値を引数で受け取り、値をコードに埋めない。
/// App Store に出すビルドは standard をそのまま渡し、開発者メニューを入れたビルドは開発者メニューで変えた値を渡す
nonisolated struct RecapTuning: Codable, Equatable, Sendable {
    /// ハイライトの枚数
    var highlightCount: Int
    /// PCC に渡す候補の枚数
    var candidateCount: Int
    /// 1 か月から選ぶ候補の上限
    var candidateLimitPerMonth: Int
    /// お気に入りの印が付いた写真を候補に優先して入れるか
    var prefersFavorites: Bool
    /// スクリーンショットを候補から外すか
    var excludesScreenshots: Bool
    /// この秒数より近い時刻に撮った写真を 1 枚にまとめる
    var burstMergeIntervalSeconds: Int
    /// PCC に渡す画像の長辺 (ピクセル)
    var imageLongEdgePixels: Int
    /// PCC を同時に呼ぶ数
    var concurrentRequestCount: Int
    /// 1 回の呼び出しを打ち切る秒数
    var requestTimeoutSeconds: Int
    /// 講評の調子と長さを決める指示文
    var commentInstructions: String
    /// 振り返りの 1 ページを見せる秒数。この秒数がたつと次のページへ進む
    var pageDurationSeconds: Double
    /// ページの切り替わりで、前のページの要素が次のページの位置へ動き終わるまでの秒数
    var pageTransitionSeconds: Double
    /// ページの数字が 0 から本当の値まで数え上がる秒数 (棒が伸び切るまでの秒数も同じ)
    var countUpSeconds: Double
    /// 書き出す画像と動画の幅 (ピクセル)
    var exportPixelWidth: Int
    /// 書き出す画像と動画の高さ (ピクセル)
    var exportPixelHeight: Int
}

extension RecapTuning {
    /// 開発者メニューで何も変えていない時に使う値。どれも PCC の実測の前に置いた仮の値で、実測の結果 (documents/measurements/) を見て決め直す
    nonisolated static let standard = RecapTuning(
        // 12: 1 か月に 1 枚の見当。1 画面に 3 列 4 行で並べられる数
        highlightCount: 12,
        // 50: 起票元の issue の合格の線 (1 日に 50 枚以上を評価できること) と同じ枚数。1 日の上限は公開されておらず、これより多く渡して足りるかは実測していない
        candidateCount: 50,
        // 5: 候補 50 枚を 12 か月で割って切り上げた数。旅行の月の写真だけで候補が埋まらないようにする
        candidateLimitPerMonth: 5,
        // true: お気に入りの印は利用者が自分で選んだ写真の印で、写真の中身を見ずに使える数少ない手がかりのため
        prefersFavorites: true,
        // true: スクリーンショットは撮った写真ではなく、1 年の振り返りに出したいものではないため
        excludesScreenshots: true,
        // 60: 撮り直しと連写を同じ場面として 1 枚にまとめる見当の秒数。根拠になる実測は無い
        burstMergeIntervalSeconds: 60,
        // 1024: 写っているものを読める大きさの見当。応答時間との兼ね合いは実測で決める
        imageLongEdgePixels: 1024,
        // 1: 1 日の上限と同時に呼べる数が公開されていないため、上限に当たりにくい側から始める
        concurrentRequestCount: 1,
        // 30: 起票元の issue の合格の線 (1 枚 10 秒以内) の 3 倍。これを超える応答は場で待てないため打ち切る
        requestTimeoutSeconds: 30,
        // 賞の名前と少しツッコミのある 2 文: 忘年会の場で読み上げて笑える長さと調子の見当。実機で読んで決め直す
        commentInstructions: """
            あなたは忘年会で 1 年の写真を振り返る司会者です。写真に写っているものを具体的に読み取り、次の 2 つを日本語で書いてください。
            賞の名前: 写真の中身に合った、少しふざけた短い賞の名前 (例: 今年いちばんの寄り道で賞)
            講評: なぜこの写真が今年の 1 枚かを、少しツッコミを入れながら 2 文で
            写っている人を悪く言わないでください。
            """,
        // 6: 数字が数え上がり (1.2 秒) 切り替わりが終わった (0.6 秒) 後に、見出しと数字を読み終えられる見当。8 ページで 48 秒になり、全体の動画が 1 分に収まる
        pageDurationSeconds: 6,
        // 0.6: 要素が大きく動くのを目で追える速さの見当。根拠になる実測は無い
        pageTransitionSeconds: 0.6,
        // 1.2: 数え上がるのが分かり、ページを見せる秒数の 5 分の 1 で止まる見当。根拠になる実測は無い
        countUpSeconds: 1.2,
        // 1080 × 1920: 縦長の画面 (9:16) をそのまま共有でき、SNS の縦長の動画と画像でよく使われる大きさ
        exportPixelWidth: 1080,
        exportPixelHeight: 1920
    )
}
