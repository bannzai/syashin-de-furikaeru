import SwiftUI

/// 振り返りのページ 2。year 年の月ごとの写真の枚数 (monthlyCounts) を 12 本の棒で見せ、棒が伸び、いちばん多い月の棒の色を変える。見た目はモックの「02 月ごとの枚数」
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

    /// 上の見出し、合計の単位、いちばん多い月の一文、12 本の棒と月の番号
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let busiest = busiestMonth(monthlyCounts: monthlyCounts)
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
                // 6: 2 つの一文の間
                VStack(alignment: .leading, spacing: recapScaled(mockPoints: 6, size: size)) {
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
                // 20: モックの数字の下の一文の大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 20, size: size)))
                .frame(width: size.width * recapPageContentWidth, alignment: .leading)
                // 合計の数字の枠の下の端のすぐ下
                .offset(x: size.width * recapPageSideInset, y: size.height * (Self.totalFrame.maxY + 0.01))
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
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// monthlyCounts (1 月から 12 月の順の枚数) のうち monthIndex 番目 (0 から) の月の棒の高さを、いちばん多い月の棒を 1 とした割合 (0〜1) で返す。
/// 12 個に足りない月ごとの枚数を渡された時は、足りない月を 0 枚として 0 を返す。どの月も 0 枚の時と空の一覧の時は、割る数を 1 にして 0 を返す
nonisolated func monthlyBarHeightRatio(monthlyCounts: [Int], monthIndex: Int) -> Double {
    Double(monthlyCounts.indices.contains(monthIndex) ? monthlyCounts[monthIndex] : 0) / Double(max(monthlyCounts.max() ?? 0, 1))
}
