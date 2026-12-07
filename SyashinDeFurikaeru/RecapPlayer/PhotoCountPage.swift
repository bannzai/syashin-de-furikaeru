import SwiftUI

/// 振り返りの動く要素の id: 1 年に撮った写真の枚数の数字。ページ 1 の大きな数字が、ページ 2 の合計の数字へ動く
nonisolated let recapPhotoCountHeroElementID = "photoCount"
/// 振り返りの動く要素の id: ページの中の角の丸い四角 (ページ 1 の右下の傾いた四角・賞の札・まとめの台・共有のページの白い板・使えない時の台)。同じ id の四角は、切り替わりで次のページの位置と大きさへ動く
nonisolated let recapPanelHeroElementID = "panel"

/// 振り返りのページ 1。year 年に撮った写真の枚数 (photoCount) が 0 から数え上がる。見た目はモックの「01 写真の枚数」
nonisolated struct PhotoCountPage: RecapPage {
    /// 振り返る年
    let year: Int
    /// year 年に撮った写真の枚数
    let photoCount: Int

    /// 枚数の数字の位置と大きさ。横はモックの左右の余白 の内側いっぱい。縦はモックで画面の中ほどに置いた数字の高さ (118 × 0.92)
    private static let numberFrame = CGRect(x: recapPageSideInset, y: 0.4, width: recapPageContentWidth, height: 0.124)

    /// 黄緑
    var backgroundColor: RecapColor {
        .lime
    }

    /// 黒
    var foregroundColor: RecapColor {
        .ink
    }

    /// 枚数
    var pageName: LocalizedStringResource {
        // ja: 枚数
        "Count"
    }

    /// 数え上がる枚数と、右下の傾いた黒い四角
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPhotoCountHeroElementID,
                kind: .number(
                    value: recapCountedUpValue(target: photoCount, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds),
                    finalValue: photoCount,
                    isCentered: false
                ),
                frame: Self.numberFrame,
                color: .ink
            ),
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.056: モックの四角の角の丸み (22 / 390)
                kind: .roundedRectangle(cornerRadius: 0.056),
                // モックの右下の 92 ポイントの四角 (右の余白 22。下はホームインジケータの上にモックの余白 28 を空ける。幅 402・高さ 874 の画面 (iPhone 17) に対する割合)
                frame: CGRect(x: 0.708, y: 0.856, width: 0.236, height: 0.105),
                color: .ink,
                // 8: モックの四角の傾き (rotate(8deg))
                rotationDegrees: 8
            ),
        ]
    }

    /// 数字の上の見出しと、数字の下の単位
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        AnyView(
            ZStack(alignment: .topLeading) {
                // ja: %@ 年に撮った写真
                Text("Photos you took in \(String(year))")
                    // 26: モックの見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 26, size: size)))
                    .lineLimit(2)
                    // 幅は左右の余白を除いた幅。高さは見出しの 2 行が入る高さで、下の端を数字の上 (モックの間 6) に揃える
                    .frame(width: size.width * recapPageContentWidth, height: size.height * 0.09, alignment: .bottomLeading)
                    .offset(x: size.width * recapPageSideInset, y: size.height * (Self.numberFrame.minY - 0.097))
                // ja: 枚
                Text("photos")
                    // 44: モックの単位の大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 44, size: size)))
                    // 数字の下の端から、モックの間 (6) だけ下
                    .offset(x: size.width * recapPageSideInset, y: size.height * (Self.numberFrame.maxY + 0.007))
            }
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}
