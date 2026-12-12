import SwiftUI
import UIKit

/// 振り返りのページ 2。year 年の月ごとの写真の枚数 (monthlyCounts) を、調整する値の形 (MonthlyPhotoCountStyle) で見せる。
/// 既定はカレンダーのような 12 か月のタイル (タイルが順に現れ、中の枚数が数え上がる)。棒の形は 12 本の棒が伸び、いちばん多い月の棒の色を変える (モックの「02 月ごとの枚数」)
nonisolated struct MonthlyPhotoCountPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 1 月から 12 月の順の写真の枚数 (12 個)
    let monthlyCounts: [Int]

    /// 1 年の合計の数字の位置と大きさ。見出しの下に、モックの大きな数字 (150 × 0.9 / 844) に近い高さで置く
    private static let totalFrame = CGRect(x: recapPageSideInset, y: 0.18, width: recapPageContentWidth, height: 0.14)

    /// 青
    var backgroundColor: RecapColor {
        .blue
    }

    /// 白
    var foregroundColor: RecapColor {
        .white
    }

    /// モックの進み具合の線: 青のページは白の 30%
    var progressTrackOpacity: Double {
        0.3
    }

    /// 月ごと
    var pageName: LocalizedStringResource {
        // ja: 月ごと
        "By month"
    }

    /// 見出しの下の 1 年の合計の数字 (前のページの大きな数字がここへ動く)
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        let total = monthlyCounts.reduce(0, +)
        return [
            RecapHeroElement(
                id: recapPhotoCountHeroElementID,
                kind: .number(value: total, finalValue: total, isCentered: false),
                frame: Self.totalFrame,
                // 桃色: モックのページ 2 の大きな数字の色
                color: .pink
            )
        ]
    }

    /// 上の見出し、合計の単位、いちばん多い月の一文と、tuning.monthlyPhotoCountStyle の形の月ごとの枚数 (12 か月のタイルか、12 本の棒と月の番号)
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let busiest = busiestMonth(monthlyCounts: monthlyCounts)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: %@ 年の月ごとの写真
                Text("Photos by month in \(String(year))")
                    // 26: モックの見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 26, size: size)))
                    .lineLimit(1)
                    // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    .frame(width: size.width * recapPageContentWidth, alignment: .leading)
                    // 0.13: 上の進み具合の線とページの名前の行 (状態表示の下から 46 ポイント。iPhone 17 では画面の高さの 11.4% まで) の下
                    .offset(x: size.width * recapPageSideInset, y: size.height * 0.13)
                VStack(alignment: .leading, spacing: recapScaled(mockPoints: Self.sentenceSpacingMockPoints, size: size)) {
                    // ja: 枚 (1 年の合計)
                    Text("photos in total")
                    Group {
                        if let busiest {
                            // ja: いちばん撮ったのは %@
                            Text("Most photos in \(recapCalendar.standaloneMonthSymbols[busiest - 1])")
                        } else {
                            // ja: %@ 年の写真はありません
                            Text("No photos in \(String(year))")
                        }
                    }
                }
                .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: Self.sentenceMockPoints, size: size)))
                .frame(width: size.width * recapPageContentWidth, alignment: .leading)
                .offset(x: size.width * recapPageSideInset, y: size.height * Self.sentencesTop)
                switch tuning.monthlyPhotoCountStyle {
                case .tiles:
                    monthlyTiles(area: Self.tilesArea(size: size), busiest: busiest, size: size, elapsedSeconds: elapsedSeconds, tuning: tuning)
                case .bars:
                    monthlyBars(busiest: busiest, size: size, elapsedSeconds: elapsedSeconds, tuning: tuning)
                }
            }
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }

    /// 合計の数字の下の 2 つの一文の文字の大きさ (幅 390 の画面でのポイント)。20: モックの数字の下の一文の大きさ
    private static let sentenceMockPoints: CGFloat = 20
    /// 合計の数字の下の 2 つの一文の間 (幅 390 の画面でのポイント)。6: モックの 2 つの一文の間
    private static let sentenceSpacingMockPoints: CGFloat = 6
    /// 合計の数字の下の 2 つの一文の上の端 (画面の高さを 1 とした割合)。合計の数字の枠の下の端のすぐ下
    private static let sentencesTop = totalFrame.maxY + 0.01

    /// タイルの間 (幅 390 の画面でのポイント)。8: モックの 12 選の写真の間と同じ
    static let tileGapMockPoints: CGFloat = 8
    /// タイルの縁から月の名前と枚数までの余白 (幅 390 の画面でのポイント)。10: モックの札の内側の余白に近い見当
    static let tilePaddingMockPoints: CGFloat = 10
    /// タイルの枚数の数字の、幅に収まる時の大きさ (幅 390 の画面でのポイント)。
    /// 30: 3 列のタイルの内側の幅 (幅 390 で約 90) に、いちばん幅の広い数字 (Unbounded Black の 0。文字の大きさの約 0.95 倍) の 3 桁が縮めずに収まる大きさ
    /// (34 では約 95 になり収まらないことを、書体の数字の幅を計って確かめた)。案の絵 documents/design/2026-12-13-monthly-tiles/ と同じ大きさ
    static let tileNumberMockPoints: CGFloat = 30

    /// size の画面で、タイルの形の 12 か月のタイルを並べる範囲 (ポイント)。横は左右の余白の内側で、縦は合計の数字の下の 2 行の一文の下から、下の余白の上まで
    @MainActor static func tilesArea(size: CGSize) -> CGRect {
        let sentenceSize = recapScaled(mockPoints: sentenceMockPoints, size: size)
        // 2 行の一文と間の下の端から、モックの見出しと数字の間に近い 16 だけ下。書体を引けない時は文字の大きさの 1.5 倍を 1 行の高さの見当にする
        let top =
            size.height * sentencesTop
            + (UIFont(name: RecapFont.zenKakuGothicNewBlack.rawValue, size: sentenceSize)?.lineHeight ?? sentenceSize * 1.5) * 2
            + recapScaled(mockPoints: sentenceSpacingMockPoints + 16, size: size)
        // 下の余白 (28 / 844) は棒の形の月の番号の下と同じ
        return CGRect(x: size.width * recapPageSideInset, y: top, width: size.width * recapPageContentWidth, height: size.height * (1 - 0.033) - top)
    }

    /// 12 か月のタイル。area (ポイント) を 3 列 4 段に分けて並べる (monthlyTileFrame)。
    /// タイルには月の名前と枚数を書き、地の色は枚数の多さ (monthlyTileFillColor)、文字の色は地の色で読みやすい方 (recapReadableTextColor) にする。0 枚の月は地を塗らず縁だけを描く。
    /// タイルは 1 月から順に現れ、現れる間に枚数が数え上がる (monthlyTileAppearProgress)
    @MainActor private func monthlyTiles(area: CGRect, busiest: Int?, size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> some View {
        let gap = recapScaled(mockPoints: Self.tileGapMockPoints, size: size)
        let padding = recapScaled(mockPoints: Self.tilePaddingMockPoints, size: size)
        // 1 枚のタイルの大きさは、どの月も同じ
        let tileSize = monthlyTileFrame(monthIndex: 0, area: area, gap: gap).size
        return ZStack(alignment: .topLeading) {
            ForEach(0..<12, id: \.self) { monthIndex in
                let count = monthlyCounts.indices.contains(monthIndex) ? monthlyCounts[monthIndex] : 0
                let fillColor = monthlyTileFillColor(monthlyCounts: monthlyCounts, monthIndex: monthIndex, busiestMonth: busiest)
                // 0 枚の月の文字は、縁と同じく地の青に沈めた白 (0.55: 縁より読める濃さの見当)
                let textColor = fillColor.map { recapReadableTextColor(background: $0).color } ?? RecapColor.white.color.opacity(0.55)
                let progress = monthlyTileAppearProgress(monthIndex: monthIndex, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
                let tileFrame = monthlyTileFrame(monthIndex: monthIndex, area: area, gap: gap)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: recapCalendar.shortStandaloneMonthSymbols[monthIndex])
                        // 14: モックの札の名前の大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 14, size: size)))
                        .foregroundStyle(textColor)
                        .lineLimit(1)
                        // 0.6: 長い言語の月の名前でもタイルの 1 行に収まるまで縮められる見当
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    RecapBigNumberText(
                        text: Int((Double(count) * progress).rounded(.down)).formatted(),
                        // どのタイルの枚数も同じ大きさで描くため、いちばん多い月の枚数の桁で大きさを決める (少ない月の数字だけが大きくならず、5 桁の月も幅に収まる)
                        finalText: (monthlyCounts.max() ?? 0).formatted(),
                        maximumSize: recapScaled(mockPoints: Self.tileNumberMockPoints, size: size),
                        width: tileSize.width - padding * 2,
                        color: textColor
                    )
                }
                .padding(padding)
                .frame(width: tileSize.width, height: tileSize.height, alignment: .topLeading)
                .background {
                    // 14: モックの札と写真の角の丸み
                    let tileShape = RoundedRectangle(cornerRadius: recapScaled(mockPoints: 14, size: size))
                    if let fillColor {
                        tileShape.fill(fillColor.color)
                    } else {
                        // 0.3: 進み具合の線のまだ見ていない部分 (progressTrackOpacity) と同じ濃さで、地を塗った月より控えめにする。2: モックのボタンの縁の太さ
                        tileShape.strokeBorder(RecapColor.white.color.opacity(0.3), lineWidth: recapScaled(mockPoints: 2, size: size))
                    }
                }
                // 0.6: 現れ始めのタイルの大きさ。小さく出て弾むように広がって見える見当
                .scaleEffect(0.6 + 0.4 * progress)
                .opacity(progress)
                .offset(x: tileFrame.minX, y: tileFrame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// 12 本の棒と月の番号。棒は数え上がりと同じ進み具合で伸び、いちばん多い月 (busiest) の棒だけを桃色にする
    @MainActor private func monthlyBars(busiest: Int?, size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> some View {
        // モックの棒の範囲: 左右の余白 の内側で、棒の間は 6 ポイント
        let barsX = size.width * recapPageSideInset
        let barGap = recapScaled(mockPoints: 6, size: size)
        let barWidth = (size.width * recapPageContentWidth - barGap * 11) / 12
        // 10: モックの月の番号の大きさ。6: 棒と月の番号の間
        let labelSize = recapScaled(mockPoints: 10, size: size)
        // 1.4: 月の番号の 1 行が上下に切れずに収まる高さの見当 (文字の大きさの 1.4 倍)
        let labelHeight = labelSize * 1.4
        // 下の余白 (28 / 844) の上に月の番号を置き、その上に棒の下の端を揃える
        let labelY = size.height * (1 - 0.033) - labelHeight
        let barBottom = labelY - recapScaled(mockPoints: 6, size: size)
        // 0.355: モックのいちばん高い棒 (300 / 844)
        let maxBarHeight = size.height * 0.355
        let progress = recapCountUpProgress(elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<12, id: \.self) { monthIndex in
                let barHeight = maxBarHeight * monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: monthIndex) * progress
                let barX = barsX + Double(monthIndex) * (barWidth + barGap)
                // 6: モックの棒の角の丸み。棒が丸みより低い時は棒の高さの半分まで
                RoundedRectangle(cornerRadius: min(recapScaled(mockPoints: 6, size: size), barHeight / 2))
                    // いちばん多い月だけ桃色、ほかの月は白 (モックの棒の色)
                    .fill((busiest == monthIndex + 1 ? RecapColor.pink : RecapColor.white).color)
                    .frame(width: barWidth, height: barHeight)
                    .offset(x: barX, y: barBottom - barHeight)
                Text(verbatim: "\(monthIndex + 1)")
                    .font(RecapFont.unboundedBlack.font(size: labelSize))
                    .lineLimit(1)
                    // 0.5: 端末の幅が狭くても 2 桁の月を省略せずに収める
                    .minimumScaleFactor(0.5)
                    .frame(width: barWidth, height: labelHeight)
                    .offset(x: barX, y: labelY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// monthlyCounts (1 月から 12 月の順の枚数) のうち monthIndex 番目 (0 から) の月の棒の高さを、いちばん多い月の棒を 1 とした割合 (0〜1) で返す。
/// 12 個に足りない月ごとの枚数を渡された時は、足りない月を 0 枚として 0 を返す。どの月も 0 枚の時と空の一覧の時は、割る数を 1 にして 0 を返す
nonisolated func monthlyBarHeightRatio(monthlyCounts: [Int], monthIndex: Int) -> Double {
    Double(monthlyCounts.indices.contains(monthIndex) ? monthlyCounts[monthIndex] : 0) / Double(max(monthlyCounts.max() ?? 0, 1))
}

/// 月ごとの写真のページのタイルの列の数。3: 3 列 4 段は 4 列 3 段よりタイルの幅が広く、5 桁の枚数も大きく書ける (案の絵 documents/design/2026-12-13-monthly-tiles/ の比較)
nonisolated let monthlyTileColumnCount = 3

/// monthIndex 番目 (0 から。0 が 1 月) の月のタイルの位置と大きさ。area (タイルを並べる範囲) を monthlyTileColumnCount 列 × 4 段に分け、タイルの間を gap だけ空ける。
/// 1 月を左上に置き、左から右、上から下へ月の順に並べる。どのタイルも同じ大きさで、最後の列・段のタイルの端は area の端に揃う
nonisolated func monthlyTileFrame(monthIndex: Int, area: CGRect, gap: CGFloat) -> CGRect {
    // 12: 1 年の月の数を列の数で割った段の数
    let rowCount = 12 / monthlyTileColumnCount
    let tileWidth = (area.width - gap * CGFloat(monthlyTileColumnCount - 1)) / CGFloat(monthlyTileColumnCount)
    let tileHeight = (area.height - gap * CGFloat(rowCount - 1)) / CGFloat(rowCount)
    return CGRect(
        x: area.minX + CGFloat(monthIndex % monthlyTileColumnCount) * (tileWidth + gap),
        y: area.minY + CGFloat(monthIndex / monthlyTileColumnCount) * (tileHeight + gap),
        width: tileWidth,
        height: tileHeight
    )
}

/// monthlyCounts (1 月から 12 月の順の枚数) のうち monthIndex 番目 (0 から) の月のタイルの地の色。
/// busiestMonth (いちばん多い月。1〜12) のタイルは桃色 (棒の形のいちばん多い月の棒と同じ)。0 枚の月 (一覧に無い月を含む) は地を塗らないため nil。
/// ほかの月は、いちばん多い月を 1 とした割合 (monthlyBarHeightRatio) が大きいほど、地の青に白を多く混ぜた色にする (割合 0 で白を 20%、割合 1 で白)
nonisolated func monthlyTileFillColor(monthlyCounts: [Int], monthIndex: Int, busiestMonth: Int?) -> RecapColor? {
    guard monthlyCounts.indices.contains(monthIndex), monthlyCounts[monthIndex] > 0 else { return nil }
    guard busiestMonth != monthIndex + 1 else { return .pink }
    // 0.2: 少ない月のタイルも地の青と見分けられる白の混ぜ具合の見当 (案の絵 documents/design/2026-12-13-monthly-tiles/ で見て決めた)
    return interpolated(from: .blue, to: .white, progress: 0.2 + 0.8 * monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: monthIndex))
}

/// ページが出てから elapsedSeconds 秒たった時の、monthIndex 番目 (0 から) の月のタイルの現れ具合 (0〜1。始めは速く、終わりはゆっくり)。枚数の数え上がりにも使う。
/// どのタイルも countUpSeconds の半分の長さで現れ、1 月から 12 月まで等しい間隔で遅れて現れ始め、12 月が countUpSeconds 秒で現れ終わる
/// (ページの動きが終わる秒数 recapMotionFinishedSeconds の絵で、どのタイルも現れ終わっているようにするため)。countUpSeconds が 0 以下の時は動きを見せず 1
nonisolated func monthlyTileAppearProgress(monthIndex: Int, elapsedSeconds: Double, countUpSeconds: Double) -> Double {
    guard countUpSeconds > 0 else { return 1 }
    // 0.5: 1 枚が現れる長さ。残りの半分を 12 か月の現れ始めのずれに使い、順に現れるのが見て取れる見当
    let appearSeconds = countUpSeconds * 0.5
    // 11: 1 月 (0) から 12 月 (11) までのずれの段の数
    return recapCountUpProgress(elapsedSeconds: elapsedSeconds - (countUpSeconds - appearSeconds) * Double(monthIndex) / 11, countUpSeconds: appearSeconds)
}
