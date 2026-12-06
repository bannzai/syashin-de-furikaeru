import SwiftUI

/// 振り返りの動く要素の id: 1 年に撮った写真の枚数の数字。ページ 1 の大きな数字が、ページ 2 の小さな合計の数字へ動く
nonisolated let recapPhotoCountHeroElementID = "photoCount"
/// 振り返りの動く要素の id: 数字や棒を載せる角の丸い四角。ページ 1 の数字の台が、ページ 2 の棒の台へ広がる
nonisolated let recapPanelHeroElementID = "panel"

/// 朱色。ページ 1 の背景色と、ページ 2 のいちばん多い月の棒の色。ページごとに背景色を大きく変える方向 (documents/DIRECTION.md「デザインの方向」) の最初の色
nonisolated let recapVermilion = RecapColor(red: 0.96, green: 0.33, blue: 0.16)
/// 青。ページ 2 の背景色とほかの月の棒の色。朱色から大きく離れた色
nonisolated let recapBlue = RecapColor(red: 0.13, green: 0.22, blue: 0.86)

/// 振り返りのページ 1。year 年に撮った写真の枚数 (photoCount) が 0 から数え上がる
nonisolated struct PhotoCountPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// year 年に撮った写真の枚数
    let photoCount: Int

    /// 朱色
    var backgroundColor: RecapColor {
        recapVermilion
    }

    /// 画面の中ほどの黄色い台と、その上で数え上がる枚数
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.04: 画面の幅の 4% の丸み。台が四角い板に見える程度に角を落とす
                kind: .roundedRectangle(cornerRadius: 0.04),
                // 左右に画面の幅の 6% を空け、画面の高さの 34% から 26% の高さに置く。上の見出しと下の単位の間で、数字がいちばん大きく見える位置
                frame: CGRect(x: 0.06, y: 0.34, width: 0.88, height: 0.26),
                // 黄色: 朱色の背景の上で黒い数字がいちばん読みやすい明るい色
                color: RecapColor(red: 1, green: 0.84, blue: 0.2)
            ),
            RecapHeroElement(
                id: recapPhotoCountHeroElementID,
                kind: .number(value: recapCountedUpValue(target: photoCount, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds), isCentered: true),
                // 台の内側 (左右に台の幅の約 5%、上下に台の高さの約 15% を空けた所)
                frame: CGRect(x: 0.1, y: 0.38, width: 0.8, height: 0.18),
                // 黒: 黄色い台の上の数字
                color: RecapColor(red: 0.08, green: 0.08, blue: 0.08)
            ),
        ]
    }

    /// 上の見出しと、台の下の単位
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 0) {
                // ja: %@ 年に撮った写真
                Text("Photos you took in \(String(year))")
                    // 0.09: 画面の幅の 9%。数字より小さく、画面の幅いっぱいに 2 行で収まる大きさ
                    .font(.system(size: size.width * 0.09, weight: .bold))
                    .foregroundStyle(.white)
                    // 画面の高さの 17% から置く (上の進み具合の線と共有・閉じるボタンの下。iPhone 17 の simulator で重ならないことを見た)
                    .padding(.top, size.height * 0.17)
                Spacer(minLength: 0)
                // ja: 枚
                Text("photos")
                    // 0.07: 見出しより一段小さい大きさ
                    .font(.system(size: size.width * 0.07, weight: .semibold))
                    .foregroundStyle(.white)
                    // 台の下 (画面の高さの 60%) の少し下に置く
                    .padding(.bottom, size.height * 0.34)
            }
            // 左右に画面の幅の 6% を空ける (台と同じ)
            .padding(.horizontal, size.width * 0.06)
            .frame(width: size.width, height: size.height, alignment: .leading)
        )
    }
}
