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
    /// 共有するものに行った場所と一緒に写った人を入れるか (最後のページの切り替え)。形の画像は、共有する画像と同じくこの値で描く
    let includesPlacesAndPeople: Bool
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
                        recapSharePreviewCard(layout: layout, page: page, includesPlacesAndPeople: includesPlacesAndPeople, screenSize: screenSize)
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
            // 8: 名前と点を 1 つのまとまりに見せる間隔。左に寄せ、右は場所と人を入れるかの切り替え (入れ物が置く。ShareSummaryPage.toggleRowFrame) に空ける
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedLayout.name)
                    // 18: ページの名前の行より大きく、見出しより小さい大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 18))
                    .lineLimit(1)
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
            .offset(x: area.minX, y: ShareSummaryPage.layoutNameRowFrame(screenSize: screenSize).minY)
        }
        .frame(width: screenSize.width, height: screenSize.height, alignment: .topLeading)
    }
}
