import CoreGraphics
import SwiftUI

/// 1 年のハイライト (12 選) の 1 枚を入れ替えるシート。page の 12 選から入れ替える 1 枚を選び、次に page の入れ替えられる写真 (月ごとのハイライトのうち 12 選に入っていないもの) から代わりの 1 枚を選ぶ。
/// 代わりを選ぶと、入れ替えた後の 12 選の並び (写真ライブラリの識別子) を onSelect に渡す。取り消すと onCancel を呼ぶ
struct YearHighlightSwapView: View {
    /// 入れ替える 12 選のページ
    let page: YearHighlightsPage
    /// 入れ替えた後の 12 選の並びを受け取る
    let onSelect: ([String]) -> Void
    /// 入れ替えずに閉じる
    let onCancel: () -> Void
    /// 入れ替える 1 枚の、12 選の中の位置 (0 から)。まだ選んでいない時は nil
    @State private var selectedHighlightIndex: Int?

    /// 3 列の格子に、まず 12 選を、入れ替える 1 枚を選んだ後は代わりにできる写真を並べる
    var body: some View {
        NavigationStack {
            ScrollView {
                if let selectedHighlightIndex {
                    if page.replacementCandidates.isEmpty {
                        // ja: 入れ替えられる写真がありません
                        Text("No other photos to swap in")
                            .foregroundStyle(.secondary)
                            .padding()
                    }
                    photoGrid(evaluations: page.replacementCandidates, identifierPrefix: "recap_swap_candidate") { candidate in
                        onSelect(
                            yearHighlightsAfterSwap(
                                highlights: page.highlights,
                                index: selectedHighlightIndex,
                                replacementAssetLocalIdentifier: candidate.assetLocalIdentifier
                            )
                        )
                    }
                } else {
                    photoGrid(evaluations: page.highlights, identifierPrefix: "recap_swap_slot") { highlight in
                        selectedHighlightIndex = page.highlights.firstIndex(of: highlight)
                    }
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // ja: キャンセル
                    Button("Cancel", action: onCancel)
                        .accessibilityIdentifier("recap_swap_cancel")
                }
            }
        }
    }

    /// 今の段階の題名。入れ替える 1 枚を選ぶ段階と、代わりの写真を選ぶ段階で変える
    private var navigationTitle: Text {
        if selectedHighlightIndex == nil {
            // ja: 入れ替える写真を選ぶ
            Text("Pick a photo to swap")
        } else {
            // ja: 代わりの写真を選ぶ
            Text("Pick a replacement")
        }
    }

    /// evaluations の写真を 3 列の格子に並べ、押した写真の評価を onTap に渡す。写真には賞の名前を添える。
    /// 各写真の accessibilityIdentifier は identifierPrefix に 1 からの番号を付けたもの
    private func photoGrid(evaluations: [PhotoEvaluation], identifierPrefix: String, onTap: @escaping (PhotoEvaluation) -> Void) -> some View {
        // 8: 写真どうしが別の写真に見える最小の隙間の見当
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(evaluations.enumerated()), id: \.offset) { index, evaluation in
                Button {
                    onTap(evaluation)
                } label: {
                    // 4: 写真と賞の名前を 1 つのまとまりに見せる間隔
                    VStack(alignment: .leading, spacing: 4) {
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                if let image = page.photoImages[evaluation.assetLocalIdentifier] {
                                    Image(decorative: image, scale: 1)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    // 灰色: 写真を読めなかった場所を、写真と同じ大きさの四角で残す (ページの描き方と同じ)
                                    Color(white: 0.5)
                                }
                            }
                            // 8: 格子の写真の角を少し落とす丸み
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text(verbatim: evaluation.awardTitle)
                            .font(.caption)
                            .lineLimit(2)
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(identifierPrefix)_\(index + 1)")
            }
        }
        .padding()
    }
}

/// highlights (今の 12 選) の index 番目 (0 から) を replacementAssetLocalIdentifier の写真に入れ替えた、12 選の並び (写真ライブラリの識別子) を返す。
/// index が範囲の外の時は並びを変えずに返す
nonisolated func yearHighlightsAfterSwap(highlights: [PhotoEvaluation], index: Int, replacementAssetLocalIdentifier: String) -> [String] {
    var assetLocalIdentifiers = highlights.map(\.assetLocalIdentifier)
    if assetLocalIdentifiers.indices.contains(index) {
        assetLocalIdentifiers[index] = replacementAssetLocalIdentifier
    }
    return assetLocalIdentifiers
}
