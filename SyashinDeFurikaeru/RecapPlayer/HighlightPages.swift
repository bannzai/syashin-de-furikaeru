import CoreGraphics
import SwiftUI

/// 振り返りの動く要素の id: ページ 5 の月の番号
nonisolated let recapHighlightMonthHeroElementID = "highlightMonth"
/// 振り返りの動く要素の id: ページ 6 の 12 選の枚数の数字
nonisolated let recapYearHighlightCountHeroElementID = "yearHighlightCount"

/// 黒に近い色。ページ 5 とページ 7 の背景色。写真の色がいちばん映える暗い面
nonisolated let recapInk = RecapColor(red: 0.07, green: 0.07, blue: 0.07)
/// 黄緑。ページ 5 の月の番号と賞の札、ページ 7 のいちばん撮った月の札の色。暗い背景の上でいちばん目立つ明るい色 (documents/design/mock-2026-12-06 の色)
nonisolated let recapLime = RecapColor(red: 0.78, green: 0.95, blue: 0.2)
/// 白。ページ 8 の、共有する画像に見立てた板の色
nonisolated let recapPaper = RecapColor(red: 1, green: 1, blue: 1)
/// 桃色。ページ 7 の 1 年のひとことの札の色 (documents/design/mock-2026-12-06 の色)
nonisolated let recapPink = RecapColor(red: 1, green: 0.25, blue: 0.64)
/// 薄紫。ページ 7 の写真の枚数の札の色 (documents/design/mock-2026-12-06 の色)
nonisolated let recapLavender = RecapColor(red: 0.77, green: 0.67, blue: 1)
/// 橙。ページ 8 の背景色 (documents/design/mock-2026-12-06 の色)
nonisolated let recapOrange = RecapColor(red: 1, green: 0.42, blue: 0.13)

/// 振り返りのページ 5 の 1 か月分。month 月の月ごとのハイライト (highlights。点数の高い順) の写真と、いちばん点数の高い 1 枚の賞の名前と講評を見せる。
/// 評価のある月ごとに 1 ページ出す (documents/DIRECTION.md「決めたこと」2026-12-06 の月ごとのハイライトのページの行)
nonisolated struct MonthlyHighlightPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 月 (1〜12)
    let month: Int
    /// その月の月ごとのハイライト。点数の高い順で、1 枚以上
    let highlights: [PhotoEvaluation]
    /// 写真ライブラリの識別子ごとの、画面に描く写真。読めなかった写真は入れない (色の四角で描く)
    let photoImages: [String: CGImage]

    /// 賞の名前と講評を載せる札の位置と大きさ。写真の下から画面の下の端の手前まで
    private static let awardFrame = CGRect(x: 0.06, y: 0.735, width: 0.88, height: 0.19)

    /// 黒に近い色
    var backgroundColor: RecapColor {
        recapInk
    }

    /// 左上の月の番号と、賞の札
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.04: ページ 1 の台と同じ丸み
                kind: .roundedRectangle(cornerRadius: 0.04),
                frame: Self.awardFrame,
                color: recapLime
            ),
            RecapHeroElement(
                id: recapHighlightMonthHeroElementID,
                kind: .number(value: month, isCentered: false),
                // 上の進み具合の線と共有・閉じるボタンの下 (画面の高さの 14% から)。幅は 2 桁の月が収まる 24%
                frame: CGRect(x: 0.06, y: 0.14, width: 0.24, height: 0.11),
                color: recapLime
            ),
        ]
    }

    /// 月の番号の横の枚数、写真、賞の札の中の賞の名前と講評
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        AnyView(
            ZStack(alignment: .topLeading) {
                // ja: 月の %lld 枚
                Text("\(highlights.count) picks of the month")
                    // 0.07: 画面の幅の 7%。月の番号より小さく、番号の横に 1 行で収まる大きさ
                    .font(.system(size: size.width * 0.07, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    // 0.5: 長い言語でも 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.5)
                    // 幅 0.62: 月の番号の右 (画面の幅の 32% から) から右の余白 (6%) まで。高さ 0.11: 月の番号の枠と同じ高さで、下の端を揃える
                    .frame(width: size.width * 0.62, height: size.height * 0.11, alignment: .bottomLeading)
                    // 月の番号 (幅 24%) の右、番号の下の端に揃える
                    .offset(x: size.width * 0.32, y: size.height * 0.14)
                ForEach(Array(zip(highlights, monthlyHighlightPhotoFrames(count: highlights.count)).enumerated()), id: \.offset) { _, pair in
                    recapPhotoTile(image: photoImages[pair.0.assetLocalIdentifier], unitFrame: pair.1, size: size)
                }
                if let best = highlights.first {
                    // 0.012: 賞の名前と講評の間を、別の段に見える程度に空ける見当 (画面の高さの 1.2%)
                    VStack(alignment: .leading, spacing: size.height * 0.012) {
                        Text(verbatim: best.awardTitle)
                            // 0.055: 画面の幅の 5.5%。札の中の見出しとして講評より一段大きい大きさ
                            .font(.system(size: size.width * 0.055, weight: .heavy))
                            .lineLimit(2)
                        Text(verbatim: best.comment)
                            // 0.038: 画面の幅の 3.8%。2 文の講評が札の中に 4 行ほどで収まる大きさ
                            .font(.system(size: size.width * 0.038, weight: .semibold))
                            .lineLimit(5)
                            // 0.7: 長い講評でも札からあふれないよう縮められる見当
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.black)
                    // 0.05: 札の内側の余白。画面の幅の 5%
                    .padding(size.width * 0.05)
                    .frame(width: Self.awardFrame.width * size.width, height: Self.awardFrame.height * size.height, alignment: .topLeading)
                    .offset(x: Self.awardFrame.minX * size.width, y: Self.awardFrame.minY * size.height)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 振り返りのページ 6。year 年の 1 年のハイライト (12 選。highlights の並びのまま) を格子に並べる。入れ物がページの下に「写真を入れ替える」のボタンを出す
nonisolated struct YearHighlightsPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 今の 1 年のハイライト (yearHighlights が返した並び)
    let highlights: [PhotoEvaluation]
    /// 12 選の 1 枚と入れ替えられる写真。月ごとのハイライトのうち 12 選に入っていないもの (1 月から 12 月の順、月の中は点数の高い順)
    let replacementCandidates: [PhotoEvaluation]
    /// 写真ライブラリの識別子ごとの、画面に描く写真。読めなかった写真は入れない (色の四角で描く)
    let photoImages: [String: CGImage]

    /// 写真を並べる範囲。見出しの下から、入れ物が出すボタンの上まで
    private static let gridFrame = CGRect(x: 0.06, y: 0.3, width: 0.88, height: 0.55)

    /// 前のページの黒から大きく変わる青 (ページ 2 と同じ色)。入れ物が上に重ねる白い進み具合の線とボタンが見える濃さにする (白い背景では見えなくなるため)
    var backgroundColor: RecapColor {
        recapBlue
    }

    /// 写真を入れ替えるボタンを出す
    var action: RecapPageAction? {
        .swapYearHighlight
    }

    /// 左上の枚数の数字と、写真の下に敷く少し明るい青の台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.04: ページ 5 の札と同じ丸み
                kind: .roundedRectangle(cornerRadius: 0.04),
                // 写真を並べる範囲を、画面の幅の 2% ずつ広げた台
                frame: Self.gridFrame.insetBy(dx: -0.02, dy: -0.01),
                // 背景より少し明るい青: 青い背景の上で写真の並びのまとまりが見える明るさ
                color: RecapColor(red: 0.25, green: 0.33, blue: 0.92)
            ),
            RecapHeroElement(
                id: recapYearHighlightCountHeroElementID,
                kind: .number(value: recapCountedUpValue(target: highlights.count, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds), isCentered: false),
                // 上の進み具合の線と共有・閉じるボタンの下 (画面の高さの 13% から)。幅は 2 桁の数字が収まる 34%
                frame: CGRect(x: 0.06, y: 0.13, width: 0.34, height: 0.11),
                // 白: 青い背景の上の数字
                color: RecapColor(red: 1, green: 1, blue: 1)
            ),
        ]
    }

    /// 数字の横の単位、見出しの下の一文、写真の格子
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        // 3: 12 枚を 3 列 × 4 段に並べる (documents/design/mock-2026-12-06 のページ 6)。枚数を変えても列の数は変えない
        let columnCount = 3
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: 選
                Text("picks")
                    // 0.1: 画面の幅の 10%。数字より小さく、数字の単位に見える大きさ
                    .font(.system(size: size.width * 0.1, weight: .heavy))
                    .foregroundStyle(.white)
                    // 幅 0.5: 数字の右から画面の右の端まで。高さ 0.11: 数字の枠と同じ高さで、下の端を揃える
                    .frame(width: size.width * 0.5, height: size.height * 0.11, alignment: .bottomLeading)
                    // 0.42: 数字の枠 (6% から幅 34%) の右の端から 2% 空けた位置。0.13: 数字の枠と同じ上の端
                    .offset(x: size.width * 0.42, y: size.height * 0.13)
                // ja: AI が選んだ %2$@ 年の %1$lld 枚
                Text("AI picked your \(highlights.count) best photos of \(String(year))")
                    // 0.045: 画面の幅の 4.5%。見出しの下の補足の大きさ
                    .font(.system(size: size.width * 0.045, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    // 幅 0.88: 左右の余白 (6%) を除いた幅。高さ 0.04: 1 行の文が収まる高さ
                    .frame(width: size.width * 0.88, height: size.height * 0.04, alignment: .leading)
                    // 0.245: 数字の枠の下の端 (24%) と、写真の台の上の端 (29%) の間
                    .offset(x: size.width * 0.06, y: size.height * 0.245)
                ForEach(Array(highlights.enumerated()), id: \.offset) { index, evaluation in
                    recapPhotoTile(
                        image: photoImages[evaluation.assetLocalIdentifier],
                        unitFrame: recapGridCellFrame(index: index, count: highlights.count, columnCount: columnCount, area: Self.gridFrame),
                        size: size
                    )
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 振り返りのページ 7。year 年の 1 年のハイライト (highlights) を 1 枚に並べ、写真の枚数 (photoCount)・いちばん撮った月 (busiestMonth) と、1 年のひとこと (yearComment) を添える。
/// このページの画像が、ページ 8 で共有するまとめの画像になる
nonisolated struct YearSummaryPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// year 年に撮った写真の枚数
    let photoCount: Int
    /// いちばん撮った月 (1〜12)。どの月も 0 枚の時は nil
    let busiestMonth: Int?
    /// 今の 1 年のハイライト (yearHighlights が返した並び)
    let highlights: [PhotoEvaluation]
    /// 写真ライブラリの識別子ごとの、画面に描く写真。読めなかった写真は入れない (色の四角で描く)
    let photoImages: [String: CGImage]
    /// 今の 12 選について PCC が書いた 1 年のひとこと。出す条件 (isYearCommentCurrent) に当たらない時と、書かせている途中・書かせられなかった時は nil
    let yearComment: String?

    /// 写真と札を載せる台の位置と大きさ
    /// 上の進み具合の線と共有・閉じるボタンの下 (画面の高さの 16% から) に置く
    private static let cardFrame = CGRect(x: 0.04, y: 0.16, width: 0.92, height: 0.8)
    /// 写真を並べる範囲 (台の内側の上)
    private static let gridFrame = CGRect(x: 0.09, y: 0.25, width: 0.82, height: 0.33)

    /// 前のページの白から大きく変わる黒に近い色
    var backgroundColor: RecapColor {
        recapInk
    }

    /// 写真と札を載せる台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.05: 台が 1 枚のカードに見える丸み
                kind: .roundedRectangle(cornerRadius: 0.05),
                frame: Self.cardFrame,
                // 背景より少し明るい灰色: 黒い背景の上で台の縁が見える明るさ
                color: RecapColor(red: 0.15, green: 0.15, blue: 0.15)
            )
        ]
    }

    /// 台の上の見出し、写真の格子、いちばん撮った月と写真の枚数の札、1 年のひとことの札
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        // 4: 12 枚を 4 列 × 3 段に並べる (documents/design/mock-2026-12-06 のページ 7)。枚数を変えても列の数は変えない
        let columnCount = 4
        // 札の段の位置 (写真の格子の下)
        let tileFrame = CGRect(x: 0.09, y: 0.6, width: 0.82, height: 0.09)
        let commentFrame = CGRect(x: 0.09, y: 0.71, width: 0.82, height: 0.21)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: わたしの %@
                Text("My \(String(year))")
                    // 0.075: 画面の幅の 7.5%。台の上の見出し
                    .font(.system(size: size.width * 0.075, weight: .heavy))
                    .foregroundStyle(.white)
                    // 幅 0.82: 写真を並べる範囲と同じ幅。高さ 0.06: 見出しの 1 行が収まる高さ
                    .frame(width: size.width * 0.82, height: size.height * 0.06, alignment: .leading)
                    // 0.09: 写真を並べる範囲と同じ左の端。0.18: 台の上の端 (16%) から 2% 下
                    .offset(x: size.width * 0.09, y: size.height * 0.18)
                ForEach(Array(highlights.enumerated()), id: \.offset) { index, evaluation in
                    recapPhotoTile(
                        image: photoImages[evaluation.assetLocalIdentifier],
                        unitFrame: recapGridCellFrame(index: index, count: highlights.count, columnCount: columnCount, area: Self.gridFrame),
                        size: size
                    )
                }
                // 0.03: 2 つの札の間を、別の札に見える程度に空ける見当 (画面の幅の 3%)
                HStack(spacing: size.width * 0.03) {
                    summaryTile(
                        // ja: いちばん撮った月
                        title: Text("Top month"),
                        // "-": どの月も 0 枚で、いちばん撮った月が無いことを、札の形を崩さずに示す記号
                        value: Text(verbatim: busiestMonth.map { recapCalendar.standaloneMonthSymbols[$0 - 1] } ?? "-"),
                        color: recapLime,
                        size: size
                    )
                    summaryTile(
                        // ja: 撮った写真
                        title: Text("Photos taken"),
                        value: Text(verbatim: photoCount.formatted()),
                        color: recapLavender,
                        size: size
                    )
                }
                .frame(width: tileFrame.width * size.width, height: tileFrame.height * size.height)
                .offset(x: tileFrame.minX * size.width, y: tileFrame.minY * size.height)
                if let yearComment {
                    // 0.01: 札の名前とひとことの間を空ける見当 (画面の高さの 1%)
                    VStack(alignment: .leading, spacing: size.height * 0.01) {
                        // ja: AI のひとこと
                        Text("AI's take")
                            // 0.032: 画面の幅の 3.2%。札の名前としてひとことより小さい大きさ
                            .font(.system(size: size.width * 0.032, weight: .bold))
                        Text(verbatim: yearComment)
                            // 0.042: 画面の幅の 4.2%。2 文のひとことが札の中に 4 行ほどで収まる大きさ
                            .font(.system(size: size.width * 0.042, weight: .heavy))
                            .lineLimit(5)
                            // 0.7: 長いひとことでも札からあふれないよう縮められる見当
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.black)
                    // 0.04: 札の内側の余白。画面の幅の 4%
                    .padding(size.width * 0.04)
                    .frame(width: commentFrame.width * size.width, height: commentFrame.height * size.height, alignment: .topLeading)
                    // 0.03: ページ 1 の台と同じく、画面の幅に対する丸み
                    .background(recapPink.color, in: RoundedRectangle(cornerRadius: size.width * 0.03))
                    .offset(x: commentFrame.minX * size.width, y: commentFrame.minY * size.height)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }

    /// 札の名前 (title) と値 (value) を color の札に載せた絵。size は画面の大きさ
    @MainActor private func summaryTile(title: Text, value: Text, color: RecapColor, size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                // 0.03: 画面の幅の 3%。札の名前として値より小さい大きさ
                .font(.system(size: size.width * 0.03, weight: .bold))
            value
                // 0.06: 画面の幅の 6%。札の値として目立つ大きさ
                .font(.system(size: size.width * 0.06, weight: .heavy))
                .lineLimit(1)
                // 0.5: 長い月の名前でも 1 行に収まるまで縮められる見当
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(.black)
        // 0.03: 札の内側の余白。画面の幅の 3%
        .padding(size.width * 0.03)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 0.03: 写真の角と同じ程度の丸み
        .background(color.color, in: RoundedRectangle(cornerRadius: size.width * 0.03))
    }
}

/// 振り返りのページ 8。最後のページで、まとめの画像 (summaryPage の画像) を共有するボタンを入れ物が出す。自動では先へ進まない (入れ物の時計が最後のページで止まるため)
nonisolated struct ShareSummaryPage: RecapPage {
    /// 共有するまとめの画像のページ (ページ 7)
    let summaryPage: YearSummaryPage

    /// 前のページの黒から大きく変わる橙
    var backgroundColor: RecapColor {
        recapOrange
    }

    /// まとめの画像を共有するボタンを出す
    var action: RecapPageAction? {
        .shareSummaryImage
    }

    /// 共有するのはまとめの画像 (ページ 7)
    var sharedImagePage: any RecapPage {
        summaryPage
    }

    /// 画面の中ほどの、共有する画像に見立てた白い板
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.04: ページ 5・6 の台と同じ丸み
                kind: .roundedRectangle(cornerRadius: 0.04),
                // 画面の中ほどに、縦長の画像 (9:16 に近い形) に見える大きさで置く
                frame: CGRect(x: 0.3, y: 0.4, width: 0.4, height: 0.36),
                // 白: 橙の背景の上で、共有する画像の板に見える色
                color: recapPaper
            )
        ]
    }

    /// 上の見出しと、白い板の中に描いたまとめの画像の縮図
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        // 白い板 (heroElements の板) の内側に、まとめの画像を縮めて描く。0.015: 板の縁が白く見える幅 (画面の幅の 1.5%)
        let thumbnail = CGRect(x: size.width * 0.3, y: size.height * 0.4, width: size.width * 0.4, height: size.height * 0.36)
            .insetBy(dx: size.width * 0.015, dy: size.width * 0.015)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: この 1 年を
                //
                // 見せびらかす
                Text("Show off your year")
                    // 0.11: 画面の幅の 11%。最後のページの呼びかけとしていちばん大きい見出し
                    .font(.system(size: size.width * 0.11, weight: .heavy))
                    .foregroundStyle(.black)
                    .lineLimit(2)
                    // 0.6: 長い言語でも 2 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    // 幅 0.88: 左右の余白 (6%) を除いた幅。高さ 0.2: 大きい見出しの 2 行が収まる高さ
                    .frame(width: size.width * 0.88, height: size.height * 0.2, alignment: .topLeading)
                    // 上の進み具合の線と共有・閉じるボタンの下 (画面の高さの 15% から)
                    .offset(x: size.width * 0.06, y: size.height * 0.15)
                RecapFrameView(
                    pages: [summaryPage],
                    position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning)),
                    tuning: tuning,
                    size: size
                )
                .scaleEffect(x: thumbnail.width / max(size.width, 1), y: thumbnail.height / max(size.height, 1), anchor: .topLeading)
                .frame(width: thumbnail.width, height: thumbnail.height, alignment: .topLeading)
                // 0.02: 板の角の丸みより少し小さい丸み
                .clipShape(RoundedRectangle(cornerRadius: size.width * 0.02))
                .offset(x: thumbnail.minX, y: thumbnail.minY)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// PCC を使えず、ページ 5〜7 の代わりに出す振り返りのページ。理由 (reason) を伝える (理由を伝える画面の作り込みは別の issue)
nonisolated struct RecapUnavailablePage: RecapPage {
    /// PCC を使えない理由
    let reason: RecapUnavailableReason

    /// 灰色: 写真の無いページで、ほかのページの鮮やかな色と区別する
    var backgroundColor: RecapColor {
        RecapColor(red: 0.2, green: 0.2, blue: 0.24)
    }

    /// 理由を載せる台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.04: ほかのページの台と同じ丸み
                kind: .roundedRectangle(cornerRadius: 0.04),
                // 見出しの下の、画面の中ほど
                frame: CGRect(x: 0.06, y: 0.34, width: 0.88, height: 0.3),
                color: recapLavender
            )
        ]
    }

    /// 上の見出しと、台の上の理由の文
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        AnyView(
            ZStack(alignment: .topLeading) {
                // ja: AI のハイライトを出せません
                Text("AI highlights aren't available")
                    // 0.08: 画面の幅の 8%。ページの見出しの大きさ
                    .font(.system(size: size.width * 0.08, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    // 幅 0.88: 左右の余白 (6%) を除いた幅。高さ 0.15: 見出しの 2 行が収まる高さ
                    .frame(width: size.width * 0.88, height: size.height * 0.15, alignment: .topLeading)
                    // 上の進み具合の線と共有・閉じるボタンの下 (画面の高さの 16% から)
                    .offset(x: size.width * 0.06, y: size.height * 0.16)
                recapUnavailableReasonText(reason: reason)
                    // 0.05: 画面の幅の 5%。台の中で数行に収まる大きさ
                    .font(.system(size: size.width * 0.05, weight: .bold))
                    .foregroundStyle(.black)
                    // 0.06: 台の内側の余白。画面の幅の 6%
                    .padding(size.width * 0.06)
                    // heroElements の台と同じ位置と大きさ
                    .frame(width: size.width * 0.88, height: size.height * 0.3, alignment: .topLeading)
                    .offset(x: size.width * 0.06, y: size.height * 0.34)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// reason を利用者に伝える文。Private Cloud Compute の名前は固有名詞として補間で埋め込む (.claude/rules/localization-guidelines.md)
@MainActor func recapUnavailableReasonText(reason: RecapUnavailableReason) -> Text {
    // ja: Private Cloud Compute
    let privateCloudComputeName = String(localized: "Private Cloud Compute")
    switch reason {
    case .deviceNotEligible:
        // ja: この iPhone では「%@」を使えないため AI がハイライトを選べませんでした
        return Text("This iPhone can't use '\(privateCloudComputeName)' so the AI couldn't pick your highlights")
    case .systemNotReady:
        // ja: 「%1$@」の準備ができていません
        //
        // 設定で「%2$@」をオンにしてもう一度試してください
        return Text(
            "'\(privateCloudComputeName)' isn't ready\nTurn on '\(String(localized: "Apple Intelligence"))' in Settings and try again"
        )
    case .quotaLimitReached(let resetDate?):
        // ja: 「%1$@」を使える上限に達しました
        //
        // %2$@ 以降にもう一度試してください
        return Text("You've reached the limit for '\(privateCloudComputeName)'\nTry again after \(resetDate.formatted(date: .abbreviated, time: .shortened))")
    case .quotaLimitReached(nil):
        // ja: 「%@」を使える上限に達しました
        //
        // 時間をおいてもう一度試してください
        return Text("You've reached the limit for '\(privateCloudComputeName)'\nTry again later")
    case .networkFailure:
        // ja: 「%@」につながりませんでした
        //
        // 通信を確かめてもう一度試してください
        return Text("Couldn't connect to '\(privateCloudComputeName)'\nCheck your connection and try again")
    case .serviceUnavailable:
        // ja: 「%@」を今は使えません
        //
        // 時間をおいてもう一度試してください
        return Text("'\(privateCloudComputeName)' isn't available right now\nTry again later")
    }
}

/// 写真 1 枚を、画面 (大きさ size) の幅と高さを 1 とした割合の unitFrame に、角を丸めて枠いっぱいに切り抜いて描く。image が nil の時 (写真を読めなかった時) は灰色の四角で描く
@MainActor func recapPhotoTile(image: CGImage?, unitFrame: CGRect, size: CGSize) -> some View {
    let tileSize = CGSize(width: unitFrame.width * size.width, height: unitFrame.height * size.height)
    return Group {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            // 灰色: 写真を読めなかった場所を、写真と同じ大きさの四角で残す
            Color(white: 0.5)
        }
    }
    .frame(width: tileSize.width, height: tileSize.height)
    // 0.025: 画面の幅の 2.5%。写真の角を少し落とす丸み (documents/design/mock-2026-12-06)
    .clipShape(RoundedRectangle(cornerRadius: size.width * 0.025))
    .offset(x: unitFrame.minX * size.width, y: unitFrame.minY * size.height)
}

/// ページ 5 で月ごとのハイライト count 枚の写真を置く場所 (画面の幅と高さを 1 とした割合)。count 個を返す。
/// 5 枚までは、1 枚目 (いちばん点数の高い写真) を左上に大きく、2 枚目を右に縦長に、3〜5 枚目を下に並べる (documents/design/mock-2026-12-06 のページ 5)。
/// 6 枚以上 (開発者メニューで月ごとのハイライトの枚数を増やした時) は、同じ範囲に 3 列の格子で並べる
nonisolated func monthlyHighlightPhotoFrames(count: Int) -> [CGRect] {
    let mockFrames = [
        CGRect(x: 0.06, y: 0.27, width: 0.57, height: 0.26),
        CGRect(x: 0.65, y: 0.27, width: 0.29, height: 0.26),
        CGRect(x: 0.06, y: 0.545, width: 0.28, height: 0.17),
        CGRect(x: 0.36, y: 0.545, width: 0.28, height: 0.17),
        CGRect(x: 0.66, y: 0.545, width: 0.28, height: 0.17),
    ]
    guard count > mockFrames.count else { return Array(mockFrames.prefix(max(count, 0))) }
    // 3: モックの下の段と同じ列の数。範囲はモックの 5 枚が占める範囲 (上の写真の上の端から下の段の下の端まで)
    return (0..<count).map { recapGridCellFrame(index: $0, count: count, columnCount: 3, area: CGRect(x: 0.06, y: 0.27, width: 0.88, height: 0.445)) }
}

/// count 枚の写真を columnCount 列の格子で area (画面の幅と高さを 1 とした割合) に並べた時の、index 番目 (0 から) の写真の位置と大きさ。
/// 段の数は写真の枚数から決め、area の高さを段で等分する。列の間は area の幅の 3%、段の間は area の高さの 2% 空ける。
/// 段が多い時は、段の間の合計が area の高さの 20% を超えないよう段の間を狭める (写真の高さが 0 にならないようにするため)
nonisolated func recapGridCellFrame(index: Int, count: Int, columnCount: Int, area: CGRect) -> CGRect {
    let columns = max(columnCount, 1)
    let rows = max((count + columns - 1) / columns, 1)
    // 0.03・0.02: 写真どうしが別の写真に見える最小の隙間の見当。0.2: 段の間の合計の上限 (写真に高さの 8 割以上を残す見当)
    let columnGap = area.width * 0.03
    let rowGap = area.height * min(0.02, 0.2 / Double(rows))
    let cellWidth = (area.width - columnGap * Double(columns - 1)) / Double(columns)
    let cellHeight = (area.height - rowGap * Double(rows - 1)) / Double(rows)
    return CGRect(
        x: area.minX + Double(index % columns) * (cellWidth + columnGap),
        y: area.minY + Double(index / columns) * (cellHeight + rowGap),
        width: cellWidth,
        height: cellHeight
    )
}
