import Foundation

/// 作りながら変えて確かめる値 (調整する値)。候補を絞る処理・PCC を呼ぶ処理・ハイライトを作る処理・振り返りの画面は、この値を引数で受け取り、値をコードに埋めない。
/// App Store に出すビルドは standard をそのまま渡し、開発者メニューを入れたビルドは開発者メニューで変えた値を渡す
nonisolated struct RecapTuning: Codable, Equatable, Sendable {
    /// 1 年のハイライト (12 選) の枚数
    var highlightCount: Int
    /// 月ごとのハイライトの、1 か月の枚数
    var monthlyHighlightCount: Int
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
    /// 候補を選ぶために中身を見る写真の上限。今年の写真から撮影日時の情報でこの枚数まで絞り、その中だけを端末の中で見る
    var contentScanPhotoLimit: Int
    /// 中身を見る時に読む画像の長辺 (ピクセル)
    var contentScanLongEdgePixels: Int
    /// 似た写真とみなす近さ。2 枚の画像の特徴の数値の距離 (featurePrintDistance) がこの値未満なら似た写真として、候補にはどちらか 1 枚だけを入れる
    var similarPhotoDistance: Double
    /// 書類・領収書・メモのような写真 (Vision が思い出として撮ったのではないと見た写真) を候補から外すか
    var excludesUtilityPhotos: Bool
    /// 写真の中身と顔を端末の中で同時に調べる数。ページに描く写真を同時に読む数にも使う
    var concurrentScanCount: Int
    /// PCC に渡す画像の長辺 (ピクセル)
    var imageLongEdgePixels: Int
    /// PCC を同時に呼ぶ数
    var concurrentRequestCount: Int
    /// 1 回の呼び出しを打ち切る秒数
    var requestTimeoutSeconds: Int
    /// 講評の調子と長さを決める指示文
    var commentInstructions: String
    /// 1 年のひとことの調子と長さを決める指示文
    var yearCommentInstructions: String
    /// 振り返りの 1 ページを見せる秒数。この秒数がたつと次のページへ進む
    var pageDurationSeconds: Double
    /// ページの切り替わりで、前のページの要素が次のページの位置へ動き終わるまでの秒数
    var pageTransitionSeconds: Double
    /// ページの数字が 0 から本当の値まで数え上がる秒数 (月ごとの写真のページの、棒が伸び切るまでの秒数と、タイルが全部現れ終わるまでの秒数も同じ)
    var countUpSeconds: Double
    /// 月ごとの写真のページ (ページ 2) の形
    var monthlyPhotoCountStyle: MonthlyPhotoCountStyle
    /// 振り返りで流す曲の大きさ (0〜1。1 が曲のファイルのままの大きさ)
    var musicVolume: Double
    /// AI が写真を選ぶのを待つ間の画面の写真の速さを決める秒数。流れる写真は、列の速さの倍率をこの秒数で割った速さ (1 秒に画面の幅の何倍か) で流れる。
    /// 動きを控える設定の時は、真ん中の 1 枚を次の写真に替えるまでの秒数
    var waitingFlipSeconds: Double
    /// AI が写真を選ぶのを待つ間の画面で、文を 1 つ出しておく秒数
    var waitingMessageSeconds: Double
    /// 行った場所のページの、1 か月に並べる場所 (地名) の数。Apple の地図のサービスへ送る座標は多くてこの数 × 12
    var placesPerMonth: Int
    /// Apple の地図のサービスへ送る座標を丸める桁 (小数点以下)
    var coordinateDecimalDigits: Int
    /// 同じ月の中で、この距離 (km) 以内の写真を 1 つの場所にまとめる
    var samePlaceDistanceKilometers: Double
    /// 行った場所のページの地図で、1 つの枠に入れる場所の範囲の上限 (経度・緯度とも、度)。これより離れた場所は小さい別の枠に出す
    var placesMapMaximumSpanDegrees: Double
    /// 行った場所のページの地図の 1 つの枠に出す範囲の下限 (経度・緯度とも、度。余白を足す前)。1 つの街だけの年に、周りの海岸線が見えるようにする広さ
    var placesMapMinimumSpanDegrees: Double
    /// 人のページに出す人数 (写真の多い人から)
    var peopleCount: Int
    /// 人として数える最少の写真の枚数。写っている写真がこれより少ない人は人のページに出さない
    var minimumPersonPhotoCount: Int
    /// 顔を調べる写真の上限。今年の写真からこの枚数まで、月に偏らないように選んで顔を調べる
    var facePhotoLimit: Int
    /// 人を束ねる時に使う顔の大きさの下限。顔の枠の長い辺が、顔を調べる画像 (長辺 facePhotoLongEdgePixels) の上でこのピクセル数より小さい顔は束ねない
    var minimumFaceSidePixels: Double
    /// 同じ人とみなす近さ。2 つの顔の数値のコサイン類似度 (-1〜1) がこの値以上なら同じ人の顔としてつなぐ
    var sameFaceSimilarity: Double
    /// 書き出す画像と動画の幅 (ピクセル)。共有するまとめの画像の縦は、形の縦横の比から決める
    var exportPixelWidth: Int
    /// 振り返りの動画の縦 (ピクセル)。横は exportPixelWidth。共有するまとめの画像には使わない
    var exportPixelHeight: Int
    /// 振り返りの動画の 1 秒あたりのコマ数
    var videoFramesPerSecond: Int
    /// 振り返りの動画の終わりで、曲の大きさを 0 まで下げるのにかける秒数。0 なら下げずに終わる
    var videoMusicFadeOutSeconds: Double
    /// 動画の書き出しで、映像と音の入力が受け取れるかを試し直す間隔 (ミリ秒)
    var videoAppendRetryMilliseconds: Double
    /// 動画の書き出しで、映像と音のどちらの入力も受け取らないまま、止まったとみなすまでの秒数
    var videoStallLimitSeconds: Double
}

/// 月ごとの写真のページ (ページ 2) の、月ごとの枚数の見せ方
nonisolated enum MonthlyPhotoCountStyle: String, Codable, CaseIterable, Sendable {
    /// カレンダーのように 12 か月のタイルを 3 列 4 段に並べ、タイルの中に月の名前と枚数を書く。枚数の多い月ほどタイルを白に近い色にし、いちばん多い月を桃色にする
    case tiles
    /// 12 本の棒を伸ばし、いちばん多い月の棒を桃色にする (モックの「02 月ごとの枚数」)
    case bars
}

extension RecapTuning {
    /// 開発者メニューで何も変えていない時に使う値。どれも PCC の実測の前に置いた仮の値で、実測の結果 (documents/measurements/) を見て決め直す
    nonisolated static let standard = RecapTuning(
        // 12: 1 か月に 1 枚の見当。1 画面に 3 列 4 行で並べられる数
        highlightCount: 12,
        // 5: owner の指定「月ごとに 5 枚ずつくらい」(https://github.com/bannzai/syashin-de-furikaeru/issues/1#issuecomment-7450530560 )
        monthlyHighlightCount: 5,
        // 60: 月ごとのハイライトの枚数 (5) × 12 か月。1 回の評価の通しで、どの月のハイライトも埋められる枚数 (documents/DIRECTION.md「決めたこと」2026-12-06 の 60 枚の行)。
        // 1 日の上限は公開されておらず、ひとことの 1 回を足した 61 回が足りるかは実測していない
        candidateCount: 60,
        // 5: 月ごとのハイライトの枚数と同じ。旅行の月の写真だけで候補が埋まらないようにし、どの月も月ごとのハイライトを埋められる上限
        candidateLimitPerMonth: 5,
        // true: お気に入りの印は利用者が自分で選んだ写真の印で、写りの点より確かな「残したい写真」の手がかりのため
        prefersFavorites: true,
        // true: スクリーンショットは撮った写真ではなく、1 年の振り返りに出したいものではないため
        excludesScreenshots: true,
        // 60: 撮り直しと連写を同じ場面として 1 枚にまとめる見当の秒数。根拠になる実測は無い
        burstMergeIntervalSeconds: 60,
        // 240: 候補の枚数 (60) の 4 倍で、1 か月に 20 枚から 5 枚を選べる見当。iPhone で調べ終えるまでの時間は実測していない (issue #2)
        contentScanPhotoLimit: 240,
        // 512: PCC に渡す長辺 (1024) の半分で、読む画素を 4 分の 1 にする見当。写りの点と似た写真の見分けがこの大きさで足りるかは iPhone で確かめていない (issue #2)
        contentScanLongEdgePixels: 512,
        // 0.5: 仮の値。CI の simulator の Vision は、どの写真にも同じ特徴の数値 (互いの近さ 0) と同じ写りの点 (-0.92) を返し、近さの尺度を測れなかった (ci-test の run 48523787568 の VISION_PROBE)。
        // iPhone で、縮めた・切り抜いた写真との近さと別の写真どうしの近さを測って決め直す (issue #2)
        similarPhotoDistance: 0.5,
        // true: 書類や領収書の写真は 1 年の振り返りに出したいものではないため (スクリーンショットを外すのと同じ理由)
        excludesUtilityPhotos: true,
        // 4: Apple Intelligence に対応した iPhone の CPU のコアの数 (6) を超えず、写真を読む待ちと Vision の計算を重ねられる見当。iPhone での速さは実測していない (issue #2)
        concurrentScanCount: 4,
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
        // 2 文: ページ 7 のまとめの画像に、12 選の下に収まって読み上げられる長さの見当。賞の名前と講評だけを材料にし、写真は渡さない。実機で読んで決め直す
        yearCommentInstructions: """
            あなたは忘年会で 1 年の写真を振り返る司会者です。今年のハイライトの写真に付けた賞の名前と講評の一覧を読み、
            この人の 1 年を、少しツッコミを入れながら日本語の 2 文でまとめてください。写っている人を悪く言わないでください。
            """,
        // 5.6: owner の指定「もう少し早くページ遷移して良さそう。0.4秒縮めよう」(6 秒から 0.4 秒縮めた。https://github.com/bannzai/syashin-de-furikaeru/issues/94 )。
        // ページの動きは数え上がり (countUpSeconds) と切り替わり (pageTransitionSeconds) の長い方の 1.2 秒で終わり、残りの 4.4 秒で見出しと数字を読む。
        // 月ごとのハイライトは評価のある月ごとに 1 ページ (多くて 12 ページ) のため、自動で進むページ 1〜7 は多くて 18 ページで 100.8 秒になる。振り返りの動画も同じ秒数で進むため、動画の長さも多くて 100.8 秒になる
        pageDurationSeconds: 5.6,
        // 0.6: 要素が大きく動くのを目で追える速さの見当。根拠になる実測は無い
        pageTransitionSeconds: 0.6,
        // 1.2: 数え上がるのが分かり、ページを見せる秒数の約 5 分の 1 で止まる見当。根拠になる実測は無い
        countUpSeconds: 1.2,
        // tiles: owner の案「「月ごとの写真」は棒グラフよりもカレンダーUIのようなタイル型で数字がタイルの中に入っている感じでもみてみたい」
        // (https://github.com/bannzai/syashin-de-furikaeru/issues/7#issuecomment-7661166918 )。棒は見比べて決められるように開発者メニューで選べる (issue #107)
        monthlyPhotoCountStyle: .tiles,
        // 0.8: ほかのアプリの音と重なった時に大きすぎない見当で、実機で聴いて決め直す
        musicVolume: 0.8,
        // 1.4: 小さい写真は約 3 秒・大きい写真は約 11 秒で画面を横切り (列の倍率 0.53・0.21 から)、流れる写真を目で追える見当。動きを控える時も 1 枚を見て取れる長さ。根拠になる実測は無い
        waitingFlipSeconds: 1.4,
        // 3: 短い文を 1 回読み切れる見当。根拠になる実測は無い
        waitingMessageSeconds: 3,
        // 2: 旅行の月に 2 つの街を回った時も出せる数で、24 か所 (2 × 12) が 1 画面に収まる見当
        placesPerMonth: 2,
        // 2: 約 1.1 km (緯度 0.01 度)。owner の決定「座標を約 1 km に丸めて送る」(documents/DIRECTION.md「決めたこと」2026-12-06)
        coordinateDecimalDigits: 2,
        // 20: 1 つの市の中を動き回った写真を 1 か所にまとめられる見当で、根拠になる実測は無い
        samePlaceDistanceKilometers: 20,
        // 40: 日本と台湾・韓国 (経度・緯度とも約 21 度に収まる) を 1 枚に入れ、ハワイ・東南アジアの奥・ヨーロッパ・アメリカを別の枠にする見当。根拠になる実測は無い
        placesMapMaximumSpanDegrees: 40,
        // 2: 約 220 km。1 つの街だけの年に、その街のある半島・湾の形が見える見当 (鎌倉なら東京湾・相模湾・伊豆半島)。
        // 1 では同梱の陸地の形の細かさ (1/100 度) で海岸線が階段のように見えた (2026-12-12 の CI の画像で見比べた)
        placesMapMinimumSpanDegrees: 2,
        // 8: モックの丸 (6 人) に 2 人を足しても 1 画面に収まる見当
        peopleCount: 8,
        // 3: 1〜2 枚だけ写り込んだ通りがかりの人を出さない見当で、根拠になる実測は無い
        minimumPersonPhotoCount: 3,
        // 20,000: owner の今年の写真の枚数 (issue #75)。公開の写真 817 枚を 20,000 枚の写真ライブラリに散らした計測で、上限 300 では出るべき人が 1 人も出ず (調べた写真の組の写真は 13 枚)、
        // 10,000 では 44%、全部を調べると 94% 出た (issue #92。scripts/face-measurement の計測)。
        // 余った Mac の simulator のテスト用の写真 20,000 枚では、押してから開くまでは上限 300 と同じ (4.9 秒) で、顔を調べ終えるまでは 683 秒 (上限 300 は 11 秒)。
        // 見つけた顔はアプリが動いている間だけ覚え、調べ終えた後に開き直すと顔の段は 0.17 秒だった (issue #92)
        facePhotoLimit: 20_000,
        // 64: 公開の写真 817 枚 (Wikimedia Commons の 97 人) で、これより小さい顔を外すと、近さ 0.48〜0.64 のどれでも別の人が 1 つの束に混ざらなかった (外さないと 0.60 まで 1 つ混ざる)。
        // 96 まで上げると出る人が減る (issue #92。scripts/face-measurement の計測)
        minimumFaceSidePixels: 64,
        // 0.52: 同じ公開の写真で、正解の付いた別の人の顔の組 (28,421 組) の類似度の最大が 0.457 で、別の人が混ざらない近さ (0.48〜0.64) の内側。
        // 出るべき人の 34/36 が出た (今までの 0.40 は 25/36 で、別の人が混ざった束が 3 つ)。顔の数を 4 倍にすると混ざらない近さの下限が 0.46 から 0.48 に上がったため、下限から間を空けた (issue #92)
        sameFaceSimilarity: 0.52,
        // 1080: SNS の縦長の画像と動画でよく使われる幅。1920: 1080 の幅で SNS の縦長の動画の形 (9:16) にする
        exportPixelWidth: 1080,
        exportPixelHeight: 1920,
        // 30: ページのいちばん長い動き (countUpSeconds) が 36 コマになり、なめらかに見える見当。60 にすると描くコマが 2 倍になり、書き出しを待つ時間が延びる
        videoFramesPerSecond: 30,
        // 2: 曲が途中で急に切れて聞こえない見当で、最後の 1 ページ (pageDurationSeconds) の中に収まる長さ。実機で聴いて決め直す
        videoMusicFadeOutSeconds: 2,
        // 1: 5 ミリ秒では 150 秒の動画の書き出しが約 1 秒から約 4.3 秒に延び、1 ミリ秒では約 1.8〜2.0 秒だった (issue #123。Devin の simulator)。短いほど待ちが減り、試す回数が増える
        videoAppendRetryMilliseconds: 1,
        // 10: 1 コマを描いて足すのにかかる時間 (simulator で 150 秒の動画の 4,500 コマを約 1〜2 秒で書いた。issue #123) より十分長く、止まった時に利用者を待たせる時間として長すぎない
        videoStallLimitSeconds: 10
    )
}
