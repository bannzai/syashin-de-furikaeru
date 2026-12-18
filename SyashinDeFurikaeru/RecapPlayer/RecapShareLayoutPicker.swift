import SwiftUI

/// 形を横に送る間の、札の大きさの倍率と傾き (度)。distance は札のまん中が画面のまん中から離れた距離 (画面の幅を 1 とし、右が正)。
/// まん中 (0) ではちょうど 1 倍・0 度で、離れるほど小さく、離れた向きへ傾き、1 枚分 (±1) より先は変わらない。視差効果を減らす設定 (reducesMotion) の時は 1 倍・0 度のまま
nonisolated func recapShareSwipeAppearance(distance: Double, reducesMotion: Bool) -> (scale: Double, rotationDegrees: Double) {
    guard !reducesMotion else { return (1, 0) }
    let clampedDistance = min(max(distance, -1), 1)
    // 0.15・6: 送っている途中 (離れた距離 0.5) で縮みと傾きが目に入り、9:16 の札も置き場所の高さからはみ出さない大きさ
    return (1 - 0.15 * abs(clampedDistance), 6 * clampedDistance)
}

/// 最後のページ (ShareSummaryPage) で、まとめの画像の形 (RecapShareLayout) を横に送って選ぶ一覧。入れ物 (RecapPlayerView) がページの絵の上に重ねる。
/// 形の画像を見せる場所 (ShareSummaryPage.previewFrame) に選んでいる形の画像を大きく見せ、その下に形の名前と、何番目の形かの点を出す。
/// 一覧の上の指の操作は一覧が受けるため、横に送る操作とタップでページを送る操作がぶつからない
struct RecapShareLayoutPicker: View {
    /// 画像にする最後のページ
    let page: ShareSummaryPage
    /// 共有するものに行った場所を入れるか (最後のページの切り替え)。形の画像は、共有する画像と同じくこの値で描く
    let includesPlaces: Bool
    /// 画面の大きさ (ページの絵と同じ、安全な領域を含む大きさ)
    let screenSize: CGSize
    /// 最後のページに着いてからの秒数。着いた時の動きが終わった後は motionSeconds のまま変えずに渡す (毎コマ変わる値を渡すと、動きが終わった後も 9 つの形の一覧を描き直し続けるため)
    let elapsedSeconds: Double
    /// 着いた時の動きが終わる秒数
    let motionSeconds: Double
    /// 視差効果を減らす設定
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// 選んでいる形。横に送ると変わる
    @Binding var selectedLayout: RecapShareLayout

    /// 形の画像の横送りの一覧と、形の名前と点
    var body: some View {
        let area = CGRect(
            x: ShareSummaryPage.previewFrame.minX * screenSize.width,
            y: ShareSummaryPage.previewFrame.minY * screenSize.height,
            width: ShareSummaryPage.previewFrame.width * screenSize.width,
            height: ShareSummaryPage.previewFrame.height * screenSize.height
        )
        ZStack(alignment: .topLeading) {
            // 一覧は画面の幅いっぱいにし、1 つの形を画面の幅の 1 枚にする。札の影が一覧の端で切れず、止まっている時に隣の形が見えないため (owner の指摘「両脇の四角いらない」)。
            // 札の脇の余白のタップも一覧が受け、前のページへは戻らない。前のページへは、札のある帯の外 (見出しのあたりと、共有のボタンの脇) の左側のタップで戻る
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(RecapShareLayout.allCases) { layout in
                        recapSharePreviewCard(layout: layout, page: page, includesPlaces: includesPlaces, screenSize: screenSize)
                            .frame(width: area.width, height: area.height)
                            .frame(width: screenSize.width)
                            .visualEffect { [reducesMotion = reducesMotion, screenWidth = screenSize.width] content, proxy in
                                let appearance = recapShareSwipeAppearance(
                                    // 1: 幅 0 の画面でも割らないための下限
                                    distance: (proxy.frame(in: .scrollView(axis: .horizontal)).midX - screenWidth / 2) / max(screenWidth, 1),
                                    reducesMotion: reducesMotion
                                )
                                return content.scaleEffect(appearance.scale).rotationEffect(.degrees(appearance.rotationDegrees))
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(layout.name))
                            .accessibilityIdentifier("recap_share_layout_\(layout.rawValue)")
                            .id(layout)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: Binding(get: { selectedLayout }, set: { selectedLayout = $0 ?? selectedLayout }))
            .frame(width: screenSize.width, height: area.height)
            .modifier(RecapShareArrivalMotion(elapsedSeconds: elapsedSeconds, motionSeconds: motionSeconds))
            // ページの絵が同じ場所に描いた最初の形の札を隠し、細い形の左右から見えないようにする
            .background(page.backgroundColor.color)
            .offset(y: area.minY)
            // 8: 名前と点を 1 つのまとまりに見せる間隔。左に寄せ、右は行った場所を入れるかの切り替え (入れ物が置く。ShareSummaryPage.toggleRowFrame) に空ける
            VStack(alignment: .leading, spacing: 8) {
                RecapShareLayoutName(name: selectedLayout.name)
                    .accessibilityIdentifier("recap_share_layout_name")
                // 6: 点どうしが別の点に見える間隔
                HStack(spacing: 6) {
                    ForEach(RecapShareLayout.allCases) { layout in
                        Circle()
                            // 0.3: 選んでいない点を、選んでいる点と見分けられる薄さ
                            .fill(page.foregroundColor.color.opacity(layout == selectedLayout ? 1 : 0.3))
                            // 7: 9 個並べても画面の幅に余り、見分けられる大きさ
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
            }
            .foregroundStyle(page.foregroundColor.color)
            .frame(width: area.width, alignment: .leading)
            .offset(x: area.minX, y: ShareSummaryPage.layoutNameRowMinY(screenSize: screenSize))
        }
        .frame(width: screenSize.width, height: screenSize.height, alignment: .topLeading)
    }
}

/// 最後のページで選んでいる形の名前の見た目。name は形の名前 (RecapShareLayout.name)。
/// 切り替えと並べて名前の行の幅に収まるかをテストで測れるよう、一覧 (RecapShareLayoutPicker) の外に置く
struct RecapShareLayoutName: View {
    /// 形の名前
    let name: LocalizedStringResource

    /// 1 行の形の名前
    var body: some View {
        Text(name)
            // 18: ページの名前の行より大きく、見出しより小さい大きさ
            .font(RecapFont.zenKakuGothicNewBlack.font(size: 18))
            .lineLimit(1)
    }
}

/// 最後のページの、共有するものに行った場所を入れるかの切り替えの見た目 (押す操作は入れ物の pageGesture が受ける)。isOn は入れるか、foregroundColor は添え書きの色。
/// 名前の行の右に収まる幅かをテストで測れるよう、入れ物 (RecapPlayerView) の外に置く
struct RecapSharePlacesToggle: View {
    /// 共有するものに行った場所を入れるか
    let isOn: Bool
    /// 添え書きの色 (ページの文字の色)
    let foregroundColor: RecapColor

    /// 見た目だけの Toggle と添え書き
    var body: some View {
        Toggle(isOn: .constant(isOn)) {
            // ja: 場所も入れる (名前の行の右に収まる短さ。読み上げは accessibilityLabel の長い文)
            Text("Add places")
                // 14: ページの名前の行 (12) より大きく、形の名前 (18) より小さい、ボタンの添え書きの大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 14))
                .foregroundStyle(foregroundColor.color)
        }
        .tint(RecapColor.ink.color)
        .fixedSize()
        .frame(height: ShareSummaryPage.toggleRowHeight)
    }
}

extension View {
    /// 最後のページの切り替えを、screenSize の画面の形の名前の行の右 (ShareSummaryPage.toggleRowFrame の右寄せ) に置いた view を返す。
    /// 親は screenSize の大きさで、左上を画面の左上にそろえて置く前提。形の名前は同じ行の左に寄せるため (RecapShareLayoutPicker)、右に寄せて重ならないようにする
    func recapShareToggleRowPlacement(screenSize: CGSize) -> some View {
        let toggleFrame = ShareSummaryPage.toggleRowFrame(screenSize: screenSize)
        return frame(width: toggleFrame.width, height: toggleFrame.height, alignment: .trailing)
            .position(x: toggleFrame.midX, y: toggleFrame.midY)
    }
}
