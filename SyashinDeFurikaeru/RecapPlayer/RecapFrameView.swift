import SwiftUI

/// 振り返りの position の時点の 1 コマ (背景・動く要素・ページだけの要素)。size の大きさで描く。
/// 暗黙のアニメーションを使わず、渡した値だけで絵が決まるため、画面にも画像の書き出しにも同じものを使う
struct RecapFrameView: View {
    /// 振り返りのページの並び
    let pages: [any RecapPage]
    /// 描く時点
    let position: RecapPlaybackPosition
    /// 調整する値
    let tuning: RecapTuning
    /// 描く大きさ (画面か、書き出す画像の大きさ)
    let size: CGSize

    /// 背景色の上に、動く要素と前後のページだけの要素を重ねる
    var body: some View {
        let appearance = recapFrameAppearance(pages: pages, position: position, tuning: tuning)
        ZStack(alignment: .topLeading) {
            appearance.backgroundColor.color
            ForEach(Array(appearance.heroElements.enumerated()), id: \.offset) { _, visibleElement in
                heroElementView(element: visibleElement.element)
                    .opacity(visibleElement.opacity)
            }
            if let fromPageIndex = position.fromPageIndex, appearance.previousContentOpacity > 0 {
                pages[fromPageIndex].content(size: size, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning), tuning: tuning)
                    .opacity(appearance.previousContentOpacity)
            }
            pages[position.pageIndex].content(size: size, elapsedSeconds: position.elapsedSeconds, tuning: tuning)
                .opacity(appearance.contentOpacity)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    /// element を、画面の幅と高さに対する割合の位置と大きさに置いた絵
    @ViewBuilder
    private func heroElementView(element: RecapHeroElement) -> some View {
        let frame = CGRect(x: element.frame.minX * size.width, y: element.frame.minY * size.height, width: element.frame.width * size.width, height: element.frame.height * size.height)
        Group {
            switch element.kind {
            case .roundedRectangle(let cornerRadius):
                // 傾きは rotationEffect ではなく図形の rotation で付ける。rotationEffect は画像の書き出し (ImageRenderer) で描き終わるのを待ちきれず、真っ黒な画像になったため
                // (CI の単体テストの run https://github.com/bannzai/syashin-de-furikaeru/actions/runs/47660111768 の「image provider timed out」)
                RoundedRectangle(cornerRadius: cornerRadius * size.width)
                    .rotation(.degrees(element.rotationDegrees))
                    .fill(element.color.color)
            case .number(let value, let finalValue, let isCentered):
                RecapBigNumberText(
                    text: value.formatted(),
                    finalText: finalValue.formatted(),
                    maximumSize: frame.height,
                    kerningRatio: recapBigNumberKerningRatio,
                    width: frame.width,
                    color: element.color.color
                )
                .frame(width: frame.width, height: frame.height, alignment: isCentered ? .center : .leading)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }
}
