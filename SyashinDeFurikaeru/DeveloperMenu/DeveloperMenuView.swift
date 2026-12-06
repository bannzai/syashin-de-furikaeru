import SwiftUI

/// 開発者メニュー。調整する値 (RecapTuning) を変えて端末に保存し、PCC の実測の画面と、見本の写真で作った振り返りを開く。hasDeveloperMenu が true のビルドでだけ、最初の画面から開ける
struct DeveloperMenuView: View {
    /// 編集中の調整する値。変えるたびに端末に保存する (既定と同じ値になった時は保存した値を消す)
    @State private var tuning = currentRecapTuning()
    /// 最後に保存できなかった時のエラーの説明。保存できている時は nil
    @State private var saveErrorDescription: String?
    /// 見本で開いた振り返りのページの並び。開いていない時は nil
    @State private var sampleRecapPages: [any RecapPage]?

    /// 調整する値の全部の入力欄・既定に戻すボタン・PCC の実測の画面と見本の振り返りへの入口を並べる
    var body: some View {
        Form {
            Section {
                // ja: ハイライトの枚数
                integerField(titleKey: "Highlight count", value: $tuning.highlightCount, identifier: "debug_tuning_highlight_count", minimum: 1)
                // ja: PCC に渡す候補の枚数
                integerField(titleKey: "Candidates sent to PCC", value: $tuning.candidateCount, identifier: "debug_tuning_candidate_count", minimum: 1)
                // ja: 1 か月から選ぶ候補の上限
                integerField(titleKey: "Candidates per month", value: $tuning.candidateLimitPerMonth, identifier: "debug_tuning_candidate_limit_per_month", minimum: 1)
                // ja: お気に入りを優先する
                Toggle("Prefer favorites", isOn: $tuning.prefersFavorites)
                    .accessibilityIdentifier("debug_tuning_prefers_favorites")
                // ja: スクリーンショットを外す
                Toggle("Exclude screenshots", isOn: $tuning.excludesScreenshots)
                    .accessibilityIdentifier("debug_tuning_excludes_screenshots")
                // ja: 近い写真をまとめる間隔 (秒)
                integerField(titleKey: "Burst merge interval (s)", value: $tuning.burstMergeIntervalSeconds, identifier: "debug_tuning_burst_merge_interval_seconds", minimum: 0)
                // ja: 画像の長辺 (px)
                integerField(titleKey: "Image long edge (px)", value: $tuning.imageLongEdgePixels, identifier: "debug_tuning_image_long_edge_pixels", minimum: 1)
                // ja: 同時に呼ぶ数
                integerField(titleKey: "Concurrent requests", value: $tuning.concurrentRequestCount, identifier: "debug_tuning_concurrent_request_count", minimum: 1)
                // ja: 打ち切りの秒数
                integerField(titleKey: "Request timeout (s)", value: $tuning.requestTimeoutSeconds, identifier: "debug_tuning_request_timeout_seconds", minimum: 1)
                VStack(alignment: .leading) {
                    // ja: 講評の指示文
                    Text("Comment instructions")
                    TextEditor(text: $tuning.commentInstructions)
                        // 160: 既定の指示文 (数行) が入力欄の中でスクロールせずに読める高さ
                        .frame(minHeight: 160)
                        .accessibilityIdentifier("debug_tuning_comment_instructions")
                }
                // ja: 1 ページを見せる秒数
                decimalField(titleKey: "Seconds per page", value: $tuning.pageDurationSeconds, identifier: "debug_tuning_page_duration_seconds", minimum: minimumRecapPageDurationSeconds)
                // ja: ページの切り替わりの秒数
                decimalField(titleKey: "Page transition (s)", value: $tuning.pageTransitionSeconds, identifier: "debug_tuning_page_transition_seconds", minimum: 0)
                // ja: 数字が数え上がる秒数
                decimalField(titleKey: "Count-up (s)", value: $tuning.countUpSeconds, identifier: "debug_tuning_count_up_seconds", minimum: 0)
                // ja: 書き出す幅 (px)
                integerField(titleKey: "Export width (px)", value: $tuning.exportPixelWidth, identifier: "debug_tuning_export_pixel_width", minimum: 1)
                // ja: 書き出す高さ (px)
                integerField(titleKey: "Export height (px)", value: $tuning.exportPixelHeight, identifier: "debug_tuning_export_pixel_height", minimum: 1)
                // ja: 既定に戻す
                Button("Reset to defaults", role: .destructive) {
                    removeSavedRecapTuning(userDefaults: .standard)
                    tuning = .standard
                }
                .accessibilityIdentifier("debug_tuning_reset")
            } header: {
                // ja: 調整する値
                Text("Tuning values")
            } footer: {
                if let saveErrorDescription {
                    Text(saveErrorDescription)
                        .foregroundStyle(.red)
                }
            }
            Section {
                NavigationLink {
                    PCCMeasurementView()
                } label: {
                    // ja: PCC の実測
                    Text("PCC measurement")
                }
                .accessibilityIdentifier("debug_open_pcc_measurement")
                // ja: 見本で振り返りを開く
                Button("Open sample recap") {
                    Task {
                        // 最初の画面と同じ関数で、写真ライブラリだけを見本に差し替えてページを作る
                        sampleRecapPages = await loadRecapPages(library: SampleRecapPhotoLibrary(), year: Calendar.current.component(.year, from: .now), calendar: .current)
                    }
                }
                .accessibilityIdentifier("debug_open_sample_recap")
            }
        }
        .fullScreenCover(isPresented: Binding(get: { sampleRecapPages != nil }, set: { if !$0 { sampleRecapPages = nil } })) {
            if let sampleRecapPages {
                RecapPlayerView(pages: sampleRecapPages, tuning: tuning, onClose: { self.sampleRecapPages = nil })
            }
        }
        // 数字のキーボードには閉じるキーが無く、入力欄の値はキーボードを閉じた時に決まるため、スクロールで閉じられるようにする
        .scrollDismissesKeyboard(.immediately)
        // ja: 開発者メニュー
        .navigationTitle("Developer Menu")
        .onChange(of: tuning) { _, newTuning in
            do {
                try store(recapTuning: newTuning, userDefaults: .standard)
                saveErrorDescription = nil
            } catch {
                saveErrorDescription = String(describing: error)
            }
        }
    }

    /// 名前が titleKey の整数の入力欄。value に入力を書き込み、identifier を accessibilityIdentifier にする。
    /// minimum より小さい入力は minimum にする (0 以下の枚数・秒数・ピクセル数では実測にならないため。間隔は 0 で「まとめない」を表せる)
    private func integerField(titleKey: LocalizedStringKey, value: Binding<Int>, identifier: String, minimum: Int) -> some View {
        LabeledContent(titleKey) {
            TextField(titleKey, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = tuningInputValue(value: $0, minimum: minimum) }), format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(identifier)
        }
    }

    /// 名前が titleKey の小数の入力欄。value に入力を書き込み、identifier を accessibilityIdentifier にする。minimum より小さい入力は minimum にする
    private func decimalField(titleKey: LocalizedStringKey, value: Binding<Double>, identifier: String, minimum: Double) -> some View {
        LabeledContent(titleKey) {
            TextField(titleKey, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = tuningInputValue(value: $0, minimum: minimum) }), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(identifier)
        }
    }
}

#Preview {
    NavigationStack {
        DeveloperMenuView()
    }
}
