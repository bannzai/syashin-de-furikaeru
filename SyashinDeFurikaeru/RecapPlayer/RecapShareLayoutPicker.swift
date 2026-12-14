import SwiftUI

/// 最後のページ (ShareSummaryPage) で、まとめの画像の形 (RecapShareLayout) を横に送って選ぶ一覧。入れ物 (RecapPlayerView) がページの絵の上に重ねる。
/// 形の画像を見せる場所 (ShareSummaryPage.previewFrame) に選んでいる形の画像を大きく見せ、その下に形の名前と、何番目の形かの点を出す。
/// 一覧の上の指の操作は一覧が受けるため、横に送る操作とタップでページを送る操作がぶつからない。一覧がまだ薄い間 (recapPageContentTouchMinimumOpacity より薄い間) は、入れ物が一覧に指の操作を渡さない
struct RecapShareLayoutPicker: View {
    /// 画像にする最後のページ
    let page: ShareSummaryPage
    /// 画面の大きさ (ページの絵と同じ、安全な領域を含む大きさ)
    let screenSize: CGSize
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
                        recapSharePreviewCard(layout: layout, page: page, screenSize: screenSize)
                            .frame(width: area.width, height: area.height)
                            .frame(width: screenSize.width)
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
            // ページの絵が同じ場所に描いた最初の形の札を隠し、細い形の左右から見えないようにする
            .background(page.backgroundColor.color)
            .offset(y: area.minY)
            // 8: 名前と点を 1 つのまとまりに見せる間隔
            VStack(spacing: 8) {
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
            .frame(width: area.width)
            // 12: 形の画像と名前の間
            .offset(x: area.minX, y: area.maxY + 12)
        }
        .frame(width: screenSize.width, height: screenSize.height, alignment: .topLeading)
    }
}
