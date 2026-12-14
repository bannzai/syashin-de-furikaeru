import SwiftUI

/// 振り返りの動画を書き出している間、振り返りの画面を覆って出す表示。出ている間に 1 本書き出し、「キャンセル」を押した時と画面から消えた時に書き出しを取り消す。
/// 取り消した時も、書きかけのファイルを消し終えてから onFinish を呼ぶ。呼び出し側は onFinish までこの表示を出し続け、前の書き出しの後片付けが次の書き出しのファイルを消さないようにする
struct RecapVideoExportView: View {
    /// 動画に入れるページの並び
    let pages: [any RecapPage]
    /// 調整する値
    let tuning: RecapTuning
    /// 動画に入れる曲のファイル。nil の時は音を入れない
    let musicURL: URL?
    /// 書き出しが終わった時 (取り消した時を含む) に、終わり方を渡して呼ぶ。呼び出し側がこの表示を消す
    let onFinish: (RecapVideoExportOutcome) -> Void
    /// 書き終えた割合 (0〜1)
    @State private var progress = 0.0
    /// 動いている書き出し。表示が出る前は nil
    @State private var exportTask: Task<URL, any Error>?
    /// 「キャンセル」を押して、書き出しの後片付けを待っているか。待っている間は「キャンセル」を薄くして押せなくする
    @State private var isCancelling = false

    /// 暗くした振り返りの画面の上に、書き出し中の文・進み具合・「キャンセル」を出す
    var body: some View {
        // 24: 文・線・ボタンを 1 つのまとまりに見せ、ボタンを線と押し間違えない間の見当
        VStack(spacing: 24) {
            // ja: 動画を作っています
            Text("Making your video")
                // 22: 振り返りのページの見出し (32 以上) より小さく、ボタンの文字 (16) より大きい見当
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 22, relativeTo: .title2))
                .foregroundStyle(RecapColor.white.color)
                .multilineTextAlignment(.center)
            ProgressView(value: progress)
                .tint(RecapColor.lime.color)
                .accessibilityIdentifier("recap_video_progress")
            Button {
                isCancelling = true
                exportTask?.cancel()
            } label: {
                // ja: キャンセル
                Text("Cancel")
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
                    .foregroundStyle(RecapColor.white.color)
                    // 160 × 52: 振り返りのほかのボタンと同じ高さで、文字の左右にも押せる範囲を広げる見当
                    .frame(minWidth: 160, minHeight: 52)
                    .contentShape(Rectangle())
            }
            .disabled(isCancelling || exportTask == nil)
            .accessibilityIdentifier("recap_video_cancel")
        }
        .padding(.horizontal, recapMockSideMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 0.85: 下のページの色が残って振り返りの中だと分かり、白い文字が橙の上でも読める濃さの見当
        .background(RecapColor.ink.color.opacity(0.85))
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isModal)
        .task {
            // 待つ間に画面が自動で消えてアプリが止まり、書き出しが途中で終わらないようにする
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            let exportTask = Task {
                try await writeRecapVideo(pages: pages, tuning: tuning, musicURL: musicURL, directory: .temporaryDirectory, fileName: "\(sharedRecapFilePrefix)video.mp4") {
                    progress = $0
                }
            }
            self.exportTask = exportTask
            onFinish(
                await withTaskCancellationHandler {
                    await recapVideoExportOutcome(exportTask: exportTask)
                } onCancel: {
                    exportTask.cancel()
                }
            )
        }
    }
}
