import SwiftUI

/// 振り返りのページ 2。year 年の月ごとの写真の枚数 (monthlyCounts) を 12 本の棒で見せ、棒が伸び、いちばん多い月の棒の色を変える
nonisolated struct MonthlyPhotoCountPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// 1 月から 12 月の順の写真の枚数 (12 個)
    let monthlyCounts: [Int]

    /// 棒を載せる白い台の位置と大きさ (画面の幅と高さを 1 とした割合)。左右に画面の幅の 6% を空け、見出しと合計の下から画面の高さの 49% を使う
    private static let panelFrame = CGRect(x: 0.06, y: 0.35, width: 0.88, height: 0.49)

    /// 前のページの朱色から大きく変わる青
    var backgroundColor: RecapColor {
        recapBlue
    }

    /// 見出しの下の 1 年の合計の数字と、棒を載せる白い台
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.03: 前のページの台より少し小さい丸み。台が大きくなっても角が丸すぎて見えないようにする
                kind: .roundedRectangle(cornerRadius: 0.03),
                frame: Self.panelFrame,
                // 白: 青い棒と朱色の棒が同じ明るさの面の上で比べられる色
                color: RecapColor(red: 1, green: 1, blue: 1)
            ),
            RecapHeroElement(
                id: recapPhotoCountHeroElementID,
                kind: .number(value: monthlyCounts.reduce(0, +), isCentered: false),
                // 見出しの下、左寄せの位置 (前のページの大きな数字が縮んでここへ動く)。幅は合計の後ろに単位を置ける 55%
                frame: CGRect(x: 0.06, y: 0.21, width: 0.55, height: 0.09),
                // 白: 青い背景の上の数字
                color: RecapColor(red: 1, green: 1, blue: 1)
            ),
        ]
    }

    /// 上の見出し、合計の単位、台の上の 12 本の棒と月の番号、いちばん多い月の一文
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let busiest = busiestMonth(monthlyCounts: monthlyCounts)
        let panel = CGRect(
            x: Self.panelFrame.minX * size.width,
            y: Self.panelFrame.minY * size.height,
            width: Self.panelFrame.width * size.width,
            height: Self.panelFrame.height * size.height
        )
        // 台の内側の余白。台の幅の 5%
        let inset = panel.width * 0.05
        // 月の番号を書く段の高さ。台の高さの 8%
        let labelHeight = panel.height * 0.08
        let barSlotWidth = (panel.width - inset * 2) / 12
        let barAreaHeight = panel.height - inset * 2 - labelHeight
        return AnyView(
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    // ja: %@ 年の月ごとの写真
                    Text("Photos by month in \(String(year))")
                        // 0.07: 画面の幅の 7%。ページ 1 の見出しより小さくし、下の棒を主役にする
                        .font(.system(size: size.width * 0.07, weight: .bold))
                        .foregroundStyle(.white)
                        // 画面の高さの 16% から置く (上の進み具合の線と共有・閉じるボタンの下。iPhone 17 の simulator で重ならないことを見た)
                        .padding(.top, size.height * 0.16)
                    Spacer(minLength: 0)
                    Group {
                        if let busiest {
                            // ja: いちばん撮ったのは %@
                            Text("Most photos in \(recapCalendar.standaloneMonthSymbols[busiest - 1])")
                        } else {
                            // ja: %@ 年の写真はありません
                            Text("No photos in \(String(year))")
                        }
                    }
                    // 0.06: 見出しより一段小さい大きさ
                    .font(.system(size: size.width * 0.06, weight: .semibold))
                    .foregroundStyle(.white)
                    // 台の下 (画面の高さの 84%) と画面の下の端の間に置く
                    Spacer(minLength: 0)
                        .frame(height: size.height * 0.07)
                }
                // 左右に画面の幅の 6% を空ける (台・合計の数字の左端と同じ)
                .padding(.horizontal, size.width * 0.06)
                .frame(width: size.width, height: size.height, alignment: .leading)
                // ja: 枚 (1 年の合計)
                Text("photos in total")
                    // 0.045: 合計の数字より小さい、添え書きの大きさ
                    .font(.system(size: size.width * 0.045, weight: .semibold))
                    .foregroundStyle(.white)
                    // 横は合計の数字の左端 (画面の幅の 6%)。縦は合計の数字の下端 (画面の高さの 30%) から画面の高さの 0.5% 下げ、数字の下に詰めて読める位置
                    .offset(x: size.width * 0.06, y: size.height * 0.305)
                ForEach(0..<12, id: \.self) { monthIndex in
                    // 12 個に足りない月ごとの枚数を渡された時は、足りない月を 0 枚として描く
                    let barHeight =
                        barAreaHeight * Double(monthlyCounts.indices.contains(monthIndex) ? monthlyCounts[monthIndex] : 0) / Double(max(monthlyCounts.max() ?? 0, 1))
                        * recapCountUpProgress(elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
                    // 0.2: 1 か月の幅の 20% の丸み。棒の先が四角すぎない程度に角を落とす
                    RoundedRectangle(cornerRadius: barSlotWidth * 0.2)
                        // いちばん多い月だけ朱色 (前のページの背景色) にし、ほかの月は背景と同じ青にする。色は「いちばん多い月か」の意味の 2 つだけ
                        .fill((busiest == monthIndex + 1 ? recapVermilion : recapBlue).color)
                        // 棒の幅は 1 か月の幅の 70%。棒の間を 30% 空けて 12 本を見分けやすくする
                        .frame(width: barSlotWidth * 0.7, height: barHeight)
                        .offset(x: panel.minX + inset + barSlotWidth * (Double(monthIndex) + 0.15), y: panel.minY + inset + barAreaHeight - barHeight)
                    Text(verbatim: "\(monthIndex + 1)")
                        // 段の高さの 70% (数字の上下に少し余白を残す) と、1 か月の幅の 45% (2 桁の月が幅に収まる) の小さい方
                        .font(.system(size: min(labelHeight * 0.7, barSlotWidth * 0.45), weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        // 0.5: 文字の幅が端末で違っても 2 桁の月を省略せずに収める
                        .minimumScaleFactor(0.5)
                        // 濃い灰色: 白い台の上で、棒より目立たずに読める色
                        .foregroundStyle(Color(.sRGB, red: 0.3, green: 0.3, blue: 0.3))
                        .frame(width: barSlotWidth, height: labelHeight)
                        .offset(x: panel.minX + inset + barSlotWidth * Double(monthIndex), y: panel.minY + inset + barAreaHeight)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}
