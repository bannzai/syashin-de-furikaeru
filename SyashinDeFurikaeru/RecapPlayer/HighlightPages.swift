import CoreGraphics
import SwiftUI

/// 振り返りの動く要素の id: ページ 5 の月の番号
nonisolated let recapHighlightMonthHeroElementID = "highlightMonth"
/// 振り返りの動く要素の id: ページ 6 の 12 選の枚数の数字
nonisolated let recapYearHighlightCountHeroElementID = "yearHighlightCount"
/// 振り返りの動く要素の id: ページ 8 の左の傾いた黒い板
nonisolated let recapShareLeftPlateHeroElementID = "shareLeftPlate"
/// 振り返りの動く要素の id: ページ 8 の右の傾いた青い板
nonisolated let recapShareRightPlateHeroElementID = "shareRightPlate"

/// 賞の札の角の丸み (画面の幅を 1 とした割合)。18: モックの賞の札の border-radius
nonisolated let recapAwardCardCornerRadius = 18 / recapMockScreenWidth

/// 写真の角の丸み (画面の幅を 1 とした割合)。共有のページの左右の板も同じ丸み。14: モックの写真の場所と左右の板の border-radius
nonisolated let recapPhotoCornerRadius = 14 / recapMockScreenWidth

/// 振り返りのページ 5 の 1 か月分。month 月の月ごとのハイライト (highlights。点数の高い順) の写真と、いちばん点数の高い 1 枚の賞の名前と講評を見せる。
/// 評価のある月ごとに 1 ページ出す (documents/DIRECTION.md「決めたこと」2026-12-06 の月ごとのハイライトのページの行)。見た目はモックの「05 月ごとのハイライト」
nonisolated struct MonthlyHighlightPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 月 (1〜12)
    let month: Int
    /// その月の月ごとのハイライト。点数の高い順で、1 枚以上
    let highlights: [PhotoEvaluation]
    /// 写真ライブラリの識別子ごとの、画面に描く写真。読めなかった写真は入れない (色の四角で描く)
    let photoImages: [String: CGImage]

    /// 賞の名前と講評を載せる札の位置と大きさ。写真の下から、画面の下の端 (ホームインジケータ) の手前まで。高さはモックの札 (賞の名前 1 行と講評 2 行) の高さ
    private static let awardFrame = CGRect(x: recapPageSideInset, y: 0.826, width: recapPageContentWidth, height: 0.135)
    /// 賞の札の中で賞の名前と講評を描ける範囲 (size の座標)。札から、モックの札の内側の余白を除いたもの
    static func awardTextArea(size: CGSize) -> CGRect {
        // 18・16: モックの札の内側の左右・上下の余白
        CGRect(
            x: awardFrame.minX * size.width,
            y: awardFrame.minY * size.height,
            width: awardFrame.width * size.width,
            height: awardFrame.height * size.height
        )
        .insetBy(dx: recapScaled(mockPoints: 18, size: size), dy: recapScaled(mockPoints: 16, size: size))
    }
    /// 月の番号の位置と大きさ。上の進み具合の線とページの名前の行の下に、モックの数字の高さ (104 × 0.9) で置く。幅は 2 桁の月が収まる見当
    private static let monthFrame = CGRect(x: recapPageSideInset, y: 0.137, width: 0.36, height: 0.107)

    /// 黒
    var backgroundColor: RecapColor {
        .ink
    }

    /// 白
    var foregroundColor: RecapColor {
        .white
    }

    /// 黄緑 (モックの進み具合の線とページの名前の行)
    var chromeColor: RecapColor {
        .lime
    }

    /// 月のハイライト
    var pageName: LocalizedStringResource {
        // ja: 月のハイライト
        "Picks of the month"
    }

    /// 左上の月の番号と、賞の札
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                kind: .roundedRectangle(cornerRadius: recapAwardCardCornerRadius),
                frame: Self.awardFrame,
                color: .lime
            ),
            RecapHeroElement(
                id: recapHighlightMonthHeroElementID,
                kind: .number(value: month, finalValue: month, isCentered: false),
                frame: Self.monthFrame,
                color: .lime
            ),
        ]
    }

    /// 月の番号の横の枚数、写真、賞の札の中の賞の名前と講評
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let monthFrame = CGRect(
            x: Self.monthFrame.minX * size.width,
            y: Self.monthFrame.minY * size.height,
            width: Self.monthFrame.width * size.width,
            height: Self.monthFrame.height * size.height
        )
        let monthText = month.formatted()
        // 大きさは動く要素の月の番号 (RecapBigNumberText) と同じ決め方にする。横の文の位置は、数え上がらないため月の番号そのものの幅で決める
        // 10: モックの月の番号と「月の 5 枚」の間
        let labelX = monthFrame.minX + recapBigNumberWidth(text: monthText, fontSize: recapBigNumberFontSize(finalText: monthText, maximumSize: monthFrame.height, width: monthFrame.width)) + recapScaled(mockPoints: 10, size: size)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: 月の %lld 枚
                Text("\(highlights.count) picks of the month")
                    // 40: モックの「月の 5 枚」の大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 40, size: size)))
                    .foregroundStyle(foregroundColor.color)
                    .lineLimit(1)
                    // 0.4: 長い言語でも月の番号の横の 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.4)
                    // 月の番号の右から右の余白まで。高さは月の番号の枠と同じで、下の端を揃える
                    .frame(width: max(size.width * (1 - recapPageSideInset) - labelX, 0), height: monthFrame.height, alignment: .bottomLeading)
                    .offset(x: labelX, y: monthFrame.minY)
                ForEach(Array(zip(highlights, monthlyHighlightPhotoFrames(count: highlights.count)).enumerated()), id: \.offset) { index, pair in
                    recapPhotoTile(image: photoImages[pair.0.assetLocalIdentifier], placeholderIndex: index, unitFrame: pair.1, size: size)
                }
                if let best = highlights.first {
                    let awardTextArea = Self.awardTextArea(size: size)
                    // 札の中に全文が収まる最初の (いちばん大きい) 倍率で描く。札の外は地と同じ黒で文字が見えなくなるため、
                    // 最小の倍率でも収まらない時は札の高さで末尾を … で切る
                    ViewThatFits(in: .vertical) {
                        ForEach(recapAwardTextScales, id: \.self) { scale in
                            monthlyAwardText(awardTitle: best.awardTitle, comment: best.comment, size: size, scale: scale, isTruncatable: false)
                        }
                        monthlyAwardText(awardTitle: best.awardTitle, comment: best.comment, size: size, scale: recapAwardTextMinimumScale, isTruncatable: true)
                    }
                    .foregroundStyle(RecapColor.ink.color)
                    .frame(width: awardTextArea.width, height: awardTextArea.height, alignment: .topLeading)
                    .offset(x: awardTextArea.minX, y: awardTextArea.minY)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 賞の札の中の文字を描く倍率の候補 (モックの文字の大きさと間に掛ける)。大きい順に試し、札に全文が収まる最初の倍率で描く
/// 0.9〜0.5: 札に収まる大きさに近い倍率を選べる刻みの見当
nonisolated let recapAwardTextScales: [CGFloat] = [1, 0.9, 0.8, 0.7, 0.6, 0.5, recapAwardTextMinimumScale]

/// 賞の札の中の文字のいちばん小さい倍率。
/// 0.4: PCC の指示文は賞の名前と講評の字数を決めていないため、モックより長い賞の名前 (22 字) と講評 (2 文で約 80 字) を
/// 札がいちばん低くなる共有の画像 (1080 × 1920) でも収められる倍率に、それより少し長い文のための余りを足した下限。
/// これでも収まらない時は末尾を … で切る (0.4 倍で収まることはテスト longAwardTextFitsAtMinimumScale で確かめる)
nonisolated let recapAwardTextMinimumScale: CGFloat = 0.4

/// 月ごとのハイライトの賞の札の中の、賞の名前と講評。文字の大きさと間はモックの値に scale を掛けたもの。幅は size の画面の賞の札の内側の幅に固定する。
/// isTruncatable が false の時は折り返した全文の高さを取り (ViewThatFits が札に収まるかを測るため)、true の時は渡された高さで末尾を … で切る
@MainActor func monthlyAwardText(awardTitle: String, comment: String, size: CGSize, scale: CGFloat, isTruncatable: Bool) -> some View {
    // 6: モックの賞の名前と講評の間
    VStack(alignment: .leading, spacing: recapScaled(mockPoints: 6 * scale, size: size)) {
        Text(verbatim: awardTitle)
            // 20: モックの賞の名前の大きさ
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 20 * scale, size: size)))
            .fixedSize(horizontal: false, vertical: !isTruncatable)
        Text(verbatim: comment)
            // 14: モックの講評の大きさ
            .font(RecapFont.zenKakuGothicNewMedium.font(size: recapScaled(mockPoints: 14 * scale, size: size)))
            // 1.6: モックの講評の行の高さ (文字の大きさに対する倍率)
            .lineSpacing(recapLineSpacing(font: .zenKakuGothicNewMedium, size: recapScaled(mockPoints: 14 * scale, size: size), lineHeightRatio: 1.6))
            .fixedSize(horizontal: false, vertical: !isTruncatable)
    }
    // ViewThatFits が候補の高さを測る時に幅を渡すかに頼らず、札の内側の幅で折り返した高さを返すため
    .frame(width: MonthlyHighlightPage.awardTextArea(size: size).width, alignment: .leading)
}

/// 振り返りのページ 6。year 年の 1 年のハイライト (12 選。highlights の並びのまま) を正方形の格子に並べる。入れ物がページの下に「写真を入れ替える」のボタンを出す。
/// 見た目はモックの「06 1 年のハイライト」
nonisolated struct YearHighlightsPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 今の 1 年のハイライト (yearHighlights が返した並び)
    let highlights: [PhotoEvaluation]
    /// 12 選の 1 枚と入れ替えられる写真。月ごとのハイライトのうち 12 選に入っていないもの (1 月から 12 月の順、月の中は点数の高い順)
    let replacementCandidates: [PhotoEvaluation]
    /// 写真ライブラリの識別子ごとの、画面に描く写真。読めなかった写真は入れない (色の四角で描く)
    let photoImages: [String: CGImage]

    /// 12 選の枚数の数字の位置と大きさ。上の進み具合の線とページの名前の行の下に、モックの数字の高さ (96 × 0.9) で置く
    private static let countFrame = CGRect(x: recapPageSideInset, y: 0.137, width: 0.5, height: 0.099)

    /// 白
    var backgroundColor: RecapColor {
        .white
    }

    /// 黒
    var foregroundColor: RecapColor {
        .ink
    }

    /// 12 選
    var pageName: LocalizedStringResource {
        // ja: 12 選
        "Top picks"
    }

    /// 写真を入れ替えるボタンを出す
    var action: RecapPageAction? {
        .swapYearHighlight
    }

    /// 左上の枚数の数字
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapYearHighlightCountHeroElementID,
                kind: .number(
                    value: recapCountedUpValue(target: highlights.count, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds),
                    finalValue: highlights.count,
                    isCentered: false
                ),
                frame: Self.countFrame,
                color: .ink
            )
        ]
    }

    /// 数字の横の単位、数字の下の一文、写真の格子
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let countFrame = CGRect(
            x: Self.countFrame.minX * size.width,
            y: Self.countFrame.minY * size.height,
            width: Self.countFrame.width * size.width,
            height: Self.countFrame.height * size.height
        )
        // 「選」の位置は、数え上がりの途中の数字も入る幅 (recapReservedNumberText) で決める。途中の数字が単位に重ならないため。10: モックの数字と「選」の間
        let unitX =
            countFrame.minX + recapBigNumberWidth(text: recapReservedNumberText(finalText: highlights.count.formatted(), font: .unboundedBlack), fontSize: recapBigNumberFontSize(finalText: highlights.count.formatted(), maximumSize: countFrame.height, width: countFrame.width))
            + recapScaled(mockPoints: 10, size: size)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: 選
                Text("picks")
                    // 40: 数字の単位に見える、モックの「選」の大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 40, size: size)))
                    .lineLimit(1)
                    // 0.5: 長い言語でも数字の横の 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.5)
                    .frame(width: max(size.width * (1 - recapPageSideInset) - unitX, 0), height: countFrame.height, alignment: .bottomLeading)
                    .offset(x: unitX, y: countFrame.minY)
                // ja: AI が選んだ %2$@ 年の %1$lld 枚
                Text("AI picked your \(highlights.count) best photos of \(String(year))")
                    // 18: モックの数字の下の一文の大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 18, size: size)))
                    .lineLimit(1)
                    // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    // 幅は左右の余白 を除いた幅。高さ 0.04: 1 行の文が収まる高さ
                    .frame(width: size.width * recapPageContentWidth, height: size.height * 0.04, alignment: .leading)
                    // 0.252: 数字の枠の下の端 (23.6%) から、モックの段の間 (14) だけ下
                    .offset(x: size.width * recapPageSideInset, y: size.height * 0.252)
                ForEach(Array(highlights.enumerated()), id: \.offset) { index, evaluation in
                    recapPhotoTile(
                        image: photoImages[evaluation.assetLocalIdentifier],
                        placeholderIndex: index,
                        // 3: モックの 3 列。8: モックの写真の間。0.3: 一文の下 (画面の高さの 30%) から並べる。
                        // 0.575: 入れ物の「写真を入れ替える」のボタンの上 (画面の高さの 88% の手前) まで。12 枚の 4 段はこの高さに収まり、幅いっぱいの大きさのまま
                        unitFrame: recapSquareGridCellFrame(index: index, count: highlights.count, columnCount: 3, originX: recapPageSideInset, originY: 0.3, width: recapPageContentWidth, height: 0.575, gap: 8, size: size),
                        size: size
                    )
                }
            }
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 振り返りのページ 7。year 年の 1 年のハイライト (highlights) を 1 枚に並べ、写真の枚数 (photoCount)・いちばん撮った月 (busiestMonth) と、1 年のひとこと (yearComment) を添える。
/// このページの画像が、ページ 8 で共有するまとめの画像になる。見た目はモックの「07 1 年のまとめ」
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

    /// 写真と札を載せる台の位置と大きさ。上の進み具合の線とページの名前の行の下から、画面の下の端 (ホームインジケータ) の手前まで。左右はモックの余白
    private static let cardFrame = CGRect(x: recapPageSideInset, y: 0.135, width: recapPageContentWidth, height: 0.826)

    /// 黒
    var backgroundColor: RecapColor {
        .ink
    }

    /// 白
    var foregroundColor: RecapColor {
        .white
    }

    /// 桃色 (モックの進み具合の線とページの名前の行)
    var chromeColor: RecapColor {
        .pink
    }

    /// まとめ
    var pageName: LocalizedStringResource {
        // ja: まとめ
        "Summary"
    }

    /// 写真と札を載せる台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.056: モックの台の角の丸み (22 / 390)
                kind: .roundedRectangle(cornerRadius: 0.056),
                frame: Self.cardFrame,
                color: .card
            )
        ]
    }

    /// 台の上の見出し、写真の格子、いちばん撮った月と写真の枚数の札、1 年のひとことの札
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        // 16: モックの台の内側の余白
        let cardPadding = recapScaled(mockPoints: 16, size: size)
        let innerX = Self.cardFrame.minX * size.width + cardPadding
        let innerWidth = Self.cardFrame.width * size.width - cardPadding * 2
        // 12: モックの台の中の段の間
        let rowGap = recapScaled(mockPoints: 12, size: size)
        let titleY = Self.cardFrame.minY * size.height + cardPadding
        // 30: モックの見出しの大きさ。1.3: 見出しの 1 行の高さ
        let titleHeight = recapScaled(mockPoints: 30 * 1.3, size: size)
        let gridY = titleY + titleHeight + rowGap
        // 4: モックの 4 列。6: モックの写真の間。枚数を変えても列の数は変えない。0.3: 12 枚の 3 段が幅いっぱいの大きさで収まり、下の札とひとことの場所を残す高さ
        let gridFrames = highlights.indices.map {
            recapSquareGridCellFrame(index: $0, count: highlights.count, columnCount: 4, originX: innerX / size.width, originY: gridY / size.height, width: innerWidth / size.width, height: 0.3, gap: 6, size: size)
        }
        let tilesY = (gridFrames.map(\.maxY).max().map { $0 * size.height } ?? gridY) + rowGap
        // 64: モックの札の高さ (名前 11 と値 24 の 2 段と、上下の余白 10)
        let tilesHeight = recapScaled(mockPoints: 64, size: size)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: わたしの %@
                Text("My \(String(year))")
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 30, size: size)))
                    .foregroundStyle(foregroundColor.color)
                    .lineLimit(1)
                    // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    .frame(width: innerWidth, height: titleHeight, alignment: .leading)
                    .offset(x: innerX, y: titleY)
                ForEach(Array(highlights.enumerated()), id: \.offset) { index, evaluation in
                    recapPhotoTile(
                        image: photoImages[evaluation.assetLocalIdentifier],
                        placeholderIndex: index,
                        unitFrame: gridFrames[index],
                        size: size,
                        // 8: モックのまとめの写真の角の丸み
                        cornerRadius: recapScaled(mockPoints: 8, size: size)
                    )
                }
                // 8: モックの 2 つの札の間
                HStack(spacing: recapScaled(mockPoints: 8, size: size)) {
                    summaryTile(
                        // ja: いちばん撮った月
                        title: Text("Top month"),
                        // "-": どの月も 0 枚で、いちばん撮った月が無いことを、札の形を崩さずに示す記号
                        value: Text(verbatim: busiestMonth.map { recapCalendar.standaloneMonthSymbols[$0 - 1] } ?? "-"),
                        valueFont: .zenKakuGothicNewBlack,
                        color: .lime,
                        size: size
                    )
                    summaryTile(
                        // ja: 撮った写真
                        title: Text("Photos taken"),
                        value: Text(verbatim: photoCount.formatted()),
                        valueFont: .unboundedBlack,
                        color: .lavender,
                        size: size
                    )
                }
                .frame(width: innerWidth, height: tilesHeight)
                .offset(x: innerX, y: tilesY)
                if let yearComment {
                    // 4: 札の名前とひとことの間
                    VStack(alignment: .leading, spacing: recapScaled(mockPoints: 4, size: size)) {
                        // ja: AI のひとこと
                        Text("AI's take")
                            // 11: モックの札の名前の大きさ
                            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 11, size: size)))
                        Text(verbatim: yearComment)
                            // 15: モックのひとことの大きさ
                            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 15, size: size)))
                            // 6: 2 文のひとことが 15 ポイントで 4〜5 行になる見当に 1 行の余りを足した数。台の下の端まで届かない
                            .lineLimit(6)
                            // 0.7: 長いひとことでも札からあふれないよう縮められる見当
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(RecapColor.ink.color)
                    // 12・14: モックの札の内側の上下・左右の余白
                    .padding(.vertical, recapScaled(mockPoints: 12, size: size))
                    .padding(.horizontal, recapScaled(mockPoints: 14, size: size))
                    .frame(width: innerWidth, alignment: .topLeading)
                    // 札の高さはひとことの行の数に合わせる (モックの札は文の高さだけで、台の下まで伸ばさない)
                    .fixedSize(horizontal: false, vertical: true)
                    // 12: モックの札の角の丸み
                    .background(RecapColor.pink.color, in: RoundedRectangle(cornerRadius: recapScaled(mockPoints: 12, size: size)))
                    .offset(x: innerX, y: tilesY + tilesHeight + rowGap)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }

    /// 札の名前 (title) と値 (value。valueFont の書体) を color の札に載せた絵。size は画面の大きさ
    @MainActor private func summaryTile(title: Text, value: Text, valueFont: RecapFont, color: RecapColor, size: CGSize) -> some View {
        // 2: 札の名前と値の間
        VStack(alignment: .leading, spacing: recapScaled(mockPoints: 2, size: size)) {
            title
                // 11: モックの札の名前の大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 11, size: size)))
            value
                // 22: 札の値として目立つ大きさ
                .font(valueFont.font(size: recapScaled(mockPoints: 22, size: size)))
                .lineLimit(1)
                // 0.4: 長い月の名前・6 桁の枚数でも 1 行に収まるまで縮められる見当
                .minimumScaleFactor(0.4)
        }
        .foregroundStyle(RecapColor.ink.color)
        // 10: モックの札の内側の余白
        .padding(recapScaled(mockPoints: 10, size: size))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // 12: モックの札の角の丸み
        .background(color.color, in: RoundedRectangle(cornerRadius: recapScaled(mockPoints: 12, size: size)))
    }
}

/// 振り返りのページ 8。最後のページで、まとめの画像 (summaryPage の画像) を共有するボタンを入れ物が出す。自動では先へ進まない (入れ物の時計が最後のページで止まるため)。
/// 見た目はモックの「08 共有」
nonisolated struct ShareSummaryPage: RecapPage {
    /// 共有するまとめの画像のページ (ページ 7)
    let summaryPage: YearSummaryPage

    /// まん中の白い板 (中にまとめの画像の縮図を描く) の位置と大きさ。モックの 118 × 210 の板を、見出しの下と入れ物のボタンの上の間のまん中に置く
    private static let centerPlateFrame = CGRect(x: 0.349, y: 0.455, width: 0.303, height: 0.249)
    /// まん中の板の角の丸み (モックの幅 390 の画面でのポイント)。16: モックのまん中の板の border-radius
    private static let centerPlateCornerRadius: CGFloat = 16
    /// 左右の傾いた板の大きさ (画面の幅と高さを 1 とした割合)。モックの 96 × 170 の板 (96 / 390・170 / 844)
    private static let sidePlateSize = CGSize(width: 0.246, height: 0.201)
    /// まん中の板と左右の板の間 (画面の幅を 1 とした割合)。14 / 390: モックの板の間
    private static let sidePlateGap = 14 / recapMockScreenWidth
    /// 左右の板の位置と大きさ。isLeft なら左の板。上下はまん中の板の中ほどに揃える
    private static func sidePlateFrame(isLeft: Bool) -> CGRect {
        CGRect(
            x: isLeft ? centerPlateFrame.minX - sidePlateGap - sidePlateSize.width : centerPlateFrame.maxX + sidePlateGap,
            y: centerPlateFrame.midY - sidePlateSize.height / 2,
            width: sidePlateSize.width,
            height: sidePlateSize.height
        )
    }

    /// 橙
    var backgroundColor: RecapColor {
        .orange
    }

    /// 黒
    var foregroundColor: RecapColor {
        .ink
    }

    /// 共有
    var pageName: LocalizedStringResource {
        // ja: 共有
        "Share"
    }

    /// まとめの画像を共有するボタンを出す
    var action: RecapPageAction? {
        .shareSummaryImage
    }

    /// 共有するのはまとめの画像 (ページ 7)
    var sharedImagePage: any RecapPage {
        summaryPage
    }

    /// 共有する画像に見立てた 3 枚の板。まん中の白い板と、その左右の傾いた黒い板と青い板
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapShareLeftPlateHeroElementID,
                kind: .roundedRectangle(cornerRadius: recapPhotoCornerRadius),
                frame: Self.sidePlateFrame(isLeft: true),
                color: .ink,
                // -8: モックの左の板の傾き (rotate(-8deg))
                rotationDegrees: -8
            ),
            RecapHeroElement(
                id: recapShareRightPlateHeroElementID,
                kind: .roundedRectangle(cornerRadius: recapPhotoCornerRadius),
                frame: Self.sidePlateFrame(isLeft: false),
                color: .blue,
                // 8: モックの右の板の傾き (rotate(8deg))
                rotationDegrees: 8
            ),
            RecapHeroElement(
                id: recapPanelHeroElementID,
                kind: .roundedRectangle(cornerRadius: Self.centerPlateCornerRadius / recapMockScreenWidth),
                frame: Self.centerPlateFrame,
                color: .white
            ),
        ]
    }

    /// 上の見出しと、白い板の中に描いたまとめの画像の縮図と板の黒い縁
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let plate = CGRect(
            x: Self.centerPlateFrame.minX * size.width,
            y: Self.centerPlateFrame.minY * size.height,
            width: Self.centerPlateFrame.width * size.width,
            height: Self.centerPlateFrame.height * size.height
        )
        // 3: モックのまん中の板の縁の太さ
        let borderWidth = recapScaled(mockPoints: 3, size: size)
        let thumbnail = plate.insetBy(dx: borderWidth * 2, dy: borderWidth * 2)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: この 1 年を
                //
                // 見せびらかす
                Text("Show off your year")
                    // 56: モックの見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 56, size: size)))
                    .foregroundStyle(foregroundColor.color)
                    .lineLimit(2)
                    // 0.6: 長い言語でも 2 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    // 幅は左右の余白 を除いた幅。高さ 0.17: 大きい見出しの 2 行が収まる高さ
                    .frame(width: size.width * recapPageContentWidth, height: size.height * 0.17, alignment: .topLeading)
                    // 上の進み具合の線とページの名前の行の下 (画面の高さの 17% から)
                    .offset(x: size.width * recapPageSideInset, y: size.height * 0.17)
                RecapFrameView(
                    pages: [summaryPage],
                    position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning)),
                    tuning: tuning,
                    size: size
                )
                .scaleEffect(x: thumbnail.width / max(size.width, 1), y: thumbnail.height / max(size.height, 1), anchor: .topLeading)
                .frame(width: thumbnail.width, height: thumbnail.height, alignment: .topLeading)
                // 10: 板の角の丸みより少し小さい丸み
                .clipShape(RoundedRectangle(cornerRadius: recapScaled(mockPoints: 10, size: size)))
                .offset(x: thumbnail.minX, y: thumbnail.minY)
                RoundedRectangle(cornerRadius: recapScaled(mockPoints: Self.centerPlateCornerRadius, size: size))
                    .strokeBorder(RecapColor.ink.color, lineWidth: borderWidth)
                    .frame(width: plate.width, height: plate.height)
                    .offset(x: plate.minX, y: plate.minY)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// PCC を使えず、ページ 5〜7 の代わりに出す振り返りのページ。理由 (reason) と、利用者が次にすることを伝える。
/// モックに無いページのため、モックの色と書体で、ページ 5 (月ごとのハイライト) と同じ黒の背景にする
nonisolated struct RecapUnavailablePage: RecapPage {
    /// PCC を使えない理由
    let reason: RecapUnavailableReason

    /// 理由を載せる台の位置と大きさ。見出しの下の、画面の中ほど
    private static let panelFrame = CGRect(x: recapPageSideInset, y: 0.36, width: recapPageContentWidth, height: 0.32)

    /// 黒
    var backgroundColor: RecapColor {
        .ink
    }

    /// 白
    var foregroundColor: RecapColor {
        .white
    }

    /// AI のハイライト
    var pageName: LocalizedStringResource {
        // ja: AI のハイライト
        "AI highlights"
    }

    /// 理由を載せる台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // ページ 5 の賞の札と同じ丸み
                kind: .roundedRectangle(cornerRadius: recapAwardCardCornerRadius),
                frame: Self.panelFrame,
                color: .lavender
            )
        ]
    }

    /// 上の見出しと、台の上の理由の文と次にすることの文 (recapUnavailableTexts)
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let texts = recapUnavailableTexts(reason: reason)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: AI のハイライトを出せません
                Text("AI highlights aren't available")
                    // 30: ページ 7 の見出しと同じ大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 30, size: size)))
                    .foregroundStyle(foregroundColor.color)
                    .lineLimit(2)
                    // 幅は左右の余白 を除いた幅。高さ 0.15: 見出しの 2 行が収まる高さ
                    .frame(width: size.width * recapPageContentWidth, height: size.height * 0.15, alignment: .topLeading)
                    // 上の進み具合の線とページの名前の行の下 (画面の高さの 17% から)
                    .offset(x: size.width * recapPageSideInset, y: size.height * 0.17)
                // 12: 理由の文と次にすることの文を別のまとまりに見せる間隔の見当
                VStack(alignment: .leading, spacing: recapScaled(mockPoints: 12, size: size)) {
                    Text(texts.reason)
                        // 20: ページ 5 の賞の名前と同じ大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 20, size: size)))
                        .accessibilityIdentifier("recap_unavailable_reason")
                    Text(texts.nextStep)
                        // 16: 理由の文より一段小さくし、理由を先に読ませる大きさ
                        .font(RecapFont.zenKakuGothicNewMedium.font(size: recapScaled(mockPoints: 16, size: size)))
                        .accessibilityIdentifier("recap_unavailable_next_step")
                }
                .foregroundStyle(RecapColor.ink.color)
                // 18: ページ 5 の札の左右の余白
                .padding(recapScaled(mockPoints: 18, size: size))
                .frame(width: Self.panelFrame.width * size.width, height: Self.panelFrame.height * size.height, alignment: .topLeading)
                .offset(x: Self.panelFrame.minX * size.width, y: Self.panelFrame.minY * size.height)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 写真 1 枚を、画面 (大きさ size) の幅と高さを 1 とした割合の unitFrame に、角を cornerRadius ポイント丸めて枠いっぱいに切り抜いて描く。
/// cornerRadius を省いた時はモックの写真の丸み (recapPhotoCornerRadius) にする。
/// image が nil の時 (写真を読めなかった時) は、モックの写真の場所と同じ色の四角 (RecapColor.photoPlaceholders の placeholderIndex 番目。足りない時は先頭から繰り返す) で描く
@MainActor func recapPhotoTile(image: CGImage?, placeholderIndex: Int, unitFrame: CGRect, size: CGSize, cornerRadius: CGFloat? = nil) -> some View {
    let tileSize = CGSize(width: unitFrame.width * size.width, height: unitFrame.height * size.height)
    return Group {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            RecapColor.photoPlaceholders[placeholderIndex % RecapColor.photoPlaceholders.count].color
        }
    }
    .frame(width: tileSize.width, height: tileSize.height)
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? recapPhotoCornerRadius * size.width))
    .offset(x: unitFrame.minX * size.width, y: unitFrame.minY * size.height)
}

/// ページ 5 で月ごとのハイライト count 枚の写真を置く場所 (画面の幅と高さを 1 とした割合)。count 個を返す。
/// 5 枚までは、モックのページ 5 の 6 列の格子 (上の段は高さ 1.4、下の段は高さ 1 の割合、間は 8 ポイント) のとおり、
/// 1 枚目 (いちばん点数の高い写真) を左上に 4 列分、2 枚目を右に 2 列分、3〜5 枚目を下の段に 2 列分ずつ並べる。
/// 格子の範囲は、月の番号の下 (画面の高さの 26%) から賞の札の上 (81%) まで。値は幅 402・高さ 874 の画面 (iPhone 17) でモックの間隔になるように決めた。
/// 6 枚以上 (開発者メニューで月ごとのハイライトの枚数を増やした時) は、同じ範囲に 3 列の格子で並べる
nonisolated func monthlyHighlightPhotoFrames(count: Int) -> [CGRect] {
    let mockFrames = [
        CGRect(x: recapPageSideInset, y: 0.26, width: 0.5846, height: 0.3155),
        CGRect(x: 0.6615, y: 0.26, width: 0.2821, height: 0.3155),
        CGRect(x: recapPageSideInset, y: 0.5847, width: 0.2821, height: 0.2253),
        CGRect(x: 0.359, y: 0.5847, width: 0.2821, height: 0.2253),
        CGRect(x: 0.6615, y: 0.5847, width: 0.2821, height: 0.2253),
    ]
    guard count > mockFrames.count else { return Array(mockFrames.prefix(max(count, 0))) }
    // 3: モックの下の段と同じ列の数。範囲はモックの 5 枚が占める範囲 (上の写真の上の端から下の段の下の端まで)
    return (0..<count).map { recapGridCellFrame(index: $0, count: count, columnCount: 3, area: CGRect(x: recapPageSideInset, y: 0.26, width: recapPageContentWidth, height: 0.55)) }
}

/// count 枚の正方形の写真を columnCount 列で並べた時の、index 番目 (0 から) の写真の位置と大きさ (画面の幅と高さを 1 とした割合)。
/// 格子は画面の (originX, originY) から幅 width・高さ height (画面の幅・高さを 1 とした割合) の範囲に並べ、写真の間はモックの幅 390 の画面での gap ポイント空ける。size は画面の大きさ。
/// 写真の 1 辺は、幅いっぱいに並べた大きさにし、段の数が多くて高さに収まらない時だけ高さに収まる大きさまで小さくする (開発者メニューで 12 選の枚数を増やした時にページからはみ出さないため)。
/// 段が多い時は、段の間の合計が高さの 20% を超えないよう写真の間を狭める (写真の 1 辺が 0 になっても間だけで高さを超えないようにするため)。
/// 高さに合わせて小さくした時は、格子を幅のまん中に寄せる (縦横比が画面と違う共有の画像 (1080 × 1920) で、右にだけ空きができないようにするため)
nonisolated func recapSquareGridCellFrame(index: Int, count: Int, columnCount: Int, originX: Double, originY: Double, width: Double, height: Double, gap: Double, size: CGSize) -> CGRect {
    let columns = max(columnCount, 1)
    let rows = max((count + columns - 1) / columns, 1)
    let gapPoints = min(recapScaled(mockPoints: gap, size: size), height * size.height * recapGridMaxTotalRowGapRatio / Double(max(rows - 1, 1)))
    let side = max(
        min(
            (width * size.width - gapPoints * Double(columns - 1)) / Double(columns),
            (height * size.height - gapPoints * Double(rows - 1)) / Double(rows)
        ),
        0
    )
    return CGRect(
        x: originX + ((width * size.width - side * Double(columns) - gapPoints * Double(columns - 1)) / 2 + Double(index % columns) * (side + gapPoints)) / max(size.width, 1),
        y: originY + Double(index / columns) * (side + gapPoints) / max(size.height, 1),
        width: side / max(size.width, 1),
        height: side / max(size.height, 1)
    )
}

/// 格子の段が多い時の、段の間の合計の上限 (格子の高さに対する割合)。recapSquareGridCellFrame と recapGridCellFrame の 2 つの格子で、段が多い時の詰め方をそろえる。
/// 0.2: 写真に格子の高さの 8 割以上を残す見当
nonisolated let recapGridMaxTotalRowGapRatio = 0.2

/// count 枚の写真を columnCount 列の格子で area (画面の幅と高さを 1 とした割合) に並べた時の、index 番目 (0 から) の写真の位置と大きさ。
/// 段の数は写真の枚数から決め、area の高さを段で等分する。列の間は area の幅の 3%、段の間は area の高さの 2% 空ける。
/// 段が多い時は、段の間の合計が area の高さの 20% を超えないよう段の間を狭める (写真の高さが 0 にならないようにするため)
nonisolated func recapGridCellFrame(index: Int, count: Int, columnCount: Int, area: CGRect) -> CGRect {
    let columns = max(columnCount, 1)
    let rows = max((count + columns - 1) / columns, 1)
    // 0.03・0.02: 写真どうしが別の写真に見える最小の隙間の見当
    let columnGap = area.width * 0.03
    let rowGap = area.height * min(0.02, recapGridMaxTotalRowGapRatio / Double(rows))
    let cellWidth = (area.width - columnGap * Double(columns - 1)) / Double(columns)
    let cellHeight = (area.height - rowGap * Double(rows - 1)) / Double(rows)
    return CGRect(
        x: area.minX + Double(index % columns) * (cellWidth + columnGap),
        y: area.minY + Double(index / columns) * (cellHeight + rowGap),
        width: cellWidth,
        height: cellHeight
    )
}
