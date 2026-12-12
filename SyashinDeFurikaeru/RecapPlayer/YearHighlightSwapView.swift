import CoreGraphics
import SwiftUI

/// 1 年のハイライト (12 選) の 1 枚を選び直すシート。12 選の 1 つの枠について、その枠の写真の月の写真 (yearHighlightSlotChoices) を、今の写真を先頭 (左上) にチェックマーク付きで並べる。
/// 12 選のページの枠をタップして開いた時 (initialSlotIndex がある時) はその枠の月の写真から始め、「写真を入れ替える」のボタンで開いた時は、先に選び直す枠を 12 選から選ぶ。
/// 今の写真と別の写真を選ぶと、選び直した後の 12 選の並び (写真ライブラリの識別子) を onSelect に渡す。今の写真を選んだ時と取り消した時は onCancel を呼ぶ。
/// ページの写真 (page.photoImages) に無い写真は、画面に出た時に loadImage で読む (振り返りを開く時に、選び直しにだけ出る写真まで読んで待たせないため)
struct YearHighlightSwapView: View {
    /// 選び直す 12 選のページ
    let page: YearHighlightsPage
    /// 開いた時に選び直す枠 (12 選の中の位置。0 から)。nil の時は先に枠を選ぶ
    let initialSlotIndex: Int?
    /// 選び直した後の 12 選の並びを受け取る
    let onSelect: ([String]) -> Void
    /// 選び直さずに閉じる
    let onCancel: () -> Void
    /// ページの写真に無い写真を、写真ライブラリの識別子から読む。読めない時は nil
    let loadImage: @Sendable (String) async -> CGImage?
    /// loadImage で読んだ写真 (写真ライブラリの識別子ごと)。シートを閉じると捨てる
    @State private var loadedImages: [String: CGImage] = [:]

    /// initialSlotIndex があればその枠の月の写真を、無ければ 12 選から選び直す枠を選ぶ画面を出す。枠を選ぶと、その枠の月の写真の画面へ進む
    var body: some View {
        NavigationStack {
            Group {
                if let initialSlotIndex {
                    slotChoices(slotIndex: initialSlotIndex)
                } else {
                    slotList
                }
            }
            .navigationDestination(for: Int.self) { slotIndex in
                slotChoices(slotIndex: slotIndex)
            }
        }
    }

    /// 12 選を並べ、選び直す枠を選ぶ画面。写真には撮った月を添える
    private var slotList: some View {
        ScrollView {
            photoGrid(evaluations: page.highlights, identifierPrefix: "recap_swap_slot", checkedIndex: nil) { index, evaluation in
                NavigationLink(value: index) {
                    photoCell(evaluation: evaluation, isChecked: false)
                }
            }
        }
        // ja: 選び直す 1 枚を選ぶ
        .navigationTitle(Text("Pick a photo to change"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { cancelToolbarItem }
    }

    /// 12 選の slotIndex 番目の枠を選び直す画面。題にその枠の写真の月を出し、その月の写真を今の写真を先頭にして並べる
    private func slotChoices(slotIndex: Int) -> some View {
        let choices = yearHighlightSlotChoices(highlights: page.highlights, slotIndex: slotIndex, monthlyEvaluations: page.monthlyEvaluations, calendar: page.calendar)
        return ScrollView {
            photoGrid(evaluations: choices, identifierPrefix: "recap_swap_choice", checkedIndex: 0) { index, evaluation in
                Button {
                    // 先頭は今の写真で、選んでも並びは変わらないため、並びを保存せずに閉じる (選び直していない 12 選を、利用者が選んだ並びとして固定しないため)
                    guard index > 0 else {
                        onCancel()
                        return
                    }
                    onSelect(yearHighlightsAfterSwap(highlights: page.highlights, index: slotIndex, replacementAssetLocalIdentifier: evaluation.assetLocalIdentifier))
                } label: {
                    photoCell(evaluation: evaluation, isChecked: index == 0)
                }
            }
            if choices.count == 1 {
                // ja: この月はほかに選べる写真がありません
                Text("No other photos from this month")
                    .foregroundStyle(.secondary)
                    .padding()
                    .accessibilityIdentifier("recap_swap_no_other_choices")
            }
        }
        .navigationTitle(page.highlights.indices.contains(slotIndex) ? slotChoicesTitle(month: page.calendar.component(.month, from: page.highlights[slotIndex].capturedAt)) : Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { cancelToolbarItem }
    }

    /// month 月 (1〜12) の写真を選ぶ画面の題
    private func slotChoicesTitle(month: Int) -> Text {
        // ja: %@の 1 枚を選ぶ
        Text("Pick a photo from \(page.calendar.standaloneMonthSymbols[(month - 1) % page.calendar.standaloneMonthSymbols.count])")
    }

    /// 選び直さずに閉じるボタン
    private var cancelToolbarItem: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            // ja: キャンセル
            Button("Cancel", action: onCancel)
                .accessibilityIdentifier("recap_swap_cancel")
        }
    }

    /// evaluations の写真を 3 列の格子に並べ、各写真を cell (並びの位置と評価から作る、押せる部品) で描く。
    /// 各写真の accessibilityIdentifier は identifierPrefix に 1 からの番号を付けたもので、checkedIndex 番目 (今の写真) は selected の特性を持つ
    private func photoGrid<Cell: View>(evaluations: [PhotoEvaluation], identifierPrefix: String, checkedIndex: Int?, @ViewBuilder cell: @escaping (Int, PhotoEvaluation) -> Cell) -> some View {
        // 8: 写真どうしが別の写真に見える最小の隙間の見当
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(evaluations.enumerated()), id: \.offset) { index, evaluation in
                cell(index, evaluation)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("\(identifierPrefix)_\(index + 1)")
                    .accessibilityAddTraits(index == checkedIndex ? .isSelected : [])
            }
        }
        .padding()
    }

    /// 1 枚の写真と、撮った月と賞の名前。isChecked の時は写真の右上にチェックマークを付ける (今の写真の印)
    private func photoCell(evaluation: PhotoEvaluation, isChecked: Bool) -> some View {
        // 4: 写真と文字を 1 つのまとまりに見せる間隔
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image = page.photoImages[evaluation.assetLocalIdentifier] ?? loadedImages[evaluation.assetLocalIdentifier] {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFill()
                    } else {
                        // 灰色: 写真を読めなかった場所と読んでいる間の場所を、写真と同じ大きさの四角で残す (ページの描き方と同じ)
                        Color(white: 0.5)
                            .task(id: evaluation.assetLocalIdentifier) {
                                guard let image = await loadImage(evaluation.assetLocalIdentifier) else { return }
                                loadedImages[evaluation.assetLocalIdentifier] = image
                            }
                    }
                }
                // 8: 格子の写真の角を少し落とす丸み
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) {
                    if isChecked {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, RecapColor.blue.color)
                            .font(.title2)
                            // 6: 写真の角の丸みに印がかからない余白
                            .padding(6)
                    }
                }
                .overlay {
                    if isChecked {
                        // 3: 今の写真を枠で囲み、ほかの写真と見分けられる太さ
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(RecapColor.blue.color, lineWidth: 3)
                    }
                }
            Text(verbatim: page.calendar.standaloneMonthSymbols[(page.calendar.component(.month, from: evaluation.capturedAt) - 1) % page.calendar.standaloneMonthSymbols.count])
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(verbatim: evaluation.awardTitle)
                .font(.caption)
                .lineLimit(2)
                .foregroundStyle(.primary)
        }
    }
}

/// 12 選 (highlights) の slotIndex 番目 (0 から) の枠を選び直す画面に並べる写真。先頭はその枠の今の写真で、その後に、その写真と同じ月 (calendar で数えた月) の
/// 評価済みの写真 (monthlyEvaluations。1 月から 12 月の順で、月の中は点数の高い順) のうち 12 選に入っていない写真を、monthlyEvaluations の順に並べる。
/// 12 選のほかの枠の写真を除くのは、同じ写真が 2 つの枠に入らないようにするため。slotIndex が範囲の外の時は空
nonisolated func yearHighlightSlotChoices(highlights: [PhotoEvaluation], slotIndex: Int, monthlyEvaluations: [[PhotoEvaluation]], calendar: Calendar) -> [PhotoEvaluation] {
    guard highlights.indices.contains(slotIndex) else { return [] }
    let monthIndex = calendar.component(.month, from: highlights[slotIndex].capturedAt) - 1
    return [highlights[slotIndex]]
        + (monthlyEvaluations.indices.contains(monthIndex) ? monthlyEvaluations[monthIndex] : []).filter { candidate in
            !highlights.contains { $0.assetLocalIdentifier == candidate.assetLocalIdentifier }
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
