import SwiftUI

/// 開発者メニューの「見本で振り返りを開く」の画面。最初の画面と同じ RecapHomeView を、見本の写真・見本の評価・見本の保存先 (sampleRecapSources) で出す。
/// PCC を使えない理由を選ぶと、PCC をその理由で使えないものとして流れを通す。「見本の評価を消す」で、評価の前の状態に戻せる
struct SampleRecapView: View {
    /// 振り返りに使う調整する値 (開発者メニューで編集中の値)
    let tuning: RecapTuning
    /// 見本で PCC を使えないものとして扱う理由。使えるものとして扱う時は nil
    @State private var unavailableReason: RecapUnavailableReason?
    /// 見本の評価の保存先の番号 (sampleRecapStore(generation:))。「見本の評価を消す」を押すたびに変え、
    /// RecapHomeView を作り直して (前の画面が進めていた評価は取り消される)「続きを評価する」の表示を決め直させる
    @State private var generation = 0

    /// PCC を使えない理由の選択・見本の評価を消すボタンと、振り返りを始める画面
    var body: some View {
        // RecapHomeView は Form の行に入れない。評価の後に行の高さが変わるのと振り返りの全画面の表示が重なると、表示されないことが simtunnel で 1 回あったため (原因は未確認)
        VStack {
            Form {
                Section {
                    // ja: PCC を使えない理由
                    Picker("PCC unavailable reason", selection: $unavailableReason) {
                        // ja: なし (使える)
                        Text("None (available)").tag(RecapUnavailableReason?.none)
                        // ja: 対応していない端末
                        Text("Device not eligible").tag(RecapUnavailableReason?.some(.deviceNotEligible))
                        // ja: 準備ができていない
                        Text("System not ready").tag(RecapUnavailableReason?.some(.systemNotReady))
                        // ja: 上限に達した
                        Text("Quota limit reached").tag(RecapUnavailableReason?.some(.quotaLimitReached(resetDate: nil)))
                        // ja: 通信できない
                        Text("Network failure").tag(RecapUnavailableReason?.some(.networkFailure))
                    }
                    .accessibilityIdentifier("debug_sample_recap_unavailable_reason")
                    // ja: 見本の評価を消す
                    Button("Delete sample evaluations", role: .destructive) {
                        // 前の番号の評価も含めて消す。消した後に前の画面の評価が書き込んでも、次の番号の保存先には混ざらない
                        try? FileManager.default.removeItem(at: sampleRecapStoresDirectory)
                        generation += 1
                    }
                    .accessibilityIdentifier("debug_delete_sample_evaluations")
                }
            }
            // 240: 理由の選択と消すボタンの 2 行が収まる高さの見当
            .frame(maxHeight: 240)
            RecapHomeView(sources: sampleRecapSources(unavailableReason: unavailableReason, generation: generation), year: recapCalendar.component(.year, from: .now), tuning: tuning)
                .padding()
                .id(generation)
            Spacer()
        }
        // ja: 見本で振り返りを開く
        .navigationTitle("Open sample recap")
    }
}
