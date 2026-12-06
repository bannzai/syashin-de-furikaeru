import SwiftUI

/// 開発者メニュー。調整する値 (RecapTuning) を変えて端末に保存し、PCC の実測の画面と、見本の写真で作った振り返りを開く。hasDeveloperMenu が true のビルドでだけ、最初の画面から開ける
struct DeveloperMenuView: View {
    /// 編集中の調整する値。変えるたびに端末に保存する (既定と同じ値になった時は保存した値を消す)
    @State private var tuning = currentRecapTuning()
    /// 最後に保存できなかった時のエラーの説明。保存できている時は nil
    @State private var saveErrorDescription: String?

    /// 調整する値の全部の入力欄・既定に戻すボタン・PCC の実測の画面と見本の振り返りへの入口を並べる
    var body: some View {
        Form {
            Section {
                // ja: ハイライトの枚数
                numberField(titleKey: "Highlight count", value: $tuning.highlightCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_highlight_count", minimum: 1)
                // ja: 月ごとのハイライトの枚数
                numberField(titleKey: "Monthly highlight count", value: $tuning.monthlyHighlightCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_monthly_highlight_count", minimum: 1)
                // ja: PCC に渡す候補の枚数
                numberField(titleKey: "Candidates sent to PCC", value: $tuning.candidateCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_candidate_count", minimum: 1)
                // ja: 1 か月から選ぶ候補の上限
                numberField(titleKey: "Candidates per month", value: $tuning.candidateLimitPerMonth, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_candidate_limit_per_month", minimum: 1)
                // ja: お気に入りを優先する
                Toggle("Prefer favorites", isOn: $tuning.prefersFavorites)
                    .accessibilityIdentifier("debug_tuning_prefers_favorites")
                // ja: スクリーンショットを外す
                Toggle("Exclude screenshots", isOn: $tuning.excludesScreenshots)
                    .accessibilityIdentifier("debug_tuning_excludes_screenshots")
                // ja: 近い写真をまとめる間隔 (秒)
                numberField(titleKey: "Burst merge interval (s)", value: $tuning.burstMergeIntervalSeconds, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_burst_merge_interval_seconds", minimum: 0)
                // ja: 画像の長辺 (px)
                numberField(titleKey: "Image long edge (px)", value: $tuning.imageLongEdgePixels, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_image_long_edge_pixels", minimum: 1)
                // ja: 同時に呼ぶ数
                numberField(titleKey: "Concurrent requests", value: $tuning.concurrentRequestCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_concurrent_request_count", minimum: 1)
                // ja: 打ち切りの秒数
                numberField(titleKey: "Request timeout (s)", value: $tuning.requestTimeoutSeconds, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_request_timeout_seconds", minimum: 1)
                VStack(alignment: .leading) {
                    // ja: 講評の指示文
                    Text("Comment instructions")
                    TextEditor(text: $tuning.commentInstructions)
                        // 160: 既定の指示文 (数行) が入力欄の中でスクロールせずに読める高さ
                        .frame(minHeight: 160)
                        .accessibilityIdentifier("debug_tuning_comment_instructions")
                }
                VStack(alignment: .leading) {
                    // ja: 1 年のひとことの指示文
                    Text("Year comment instructions")
                    TextEditor(text: $tuning.yearCommentInstructions)
                        // 160: 既定の指示文 (数行) が入力欄の中でスクロールせずに読める高さ
                        .frame(minHeight: 160)
                        .accessibilityIdentifier("debug_tuning_year_comment_instructions")
                }
                // ja: 1 ページを見せる秒数
                numberField(titleKey: "Seconds per page", value: $tuning.pageDurationSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_page_duration_seconds", minimum: minimumRecapPageDurationSeconds)
                // ja: ページの切り替わりの秒数
                numberField(titleKey: "Page transition (s)", value: $tuning.pageTransitionSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_page_transition_seconds", minimum: 0)
                // ja: 数字が数え上がる秒数
                numberField(titleKey: "Count-up (s)", value: $tuning.countUpSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_count_up_seconds", minimum: 0)
                // ja: 書き出す幅 (px)
                numberField(titleKey: "Export width (px)", value: $tuning.exportPixelWidth, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_export_pixel_width", minimum: 1)
                // ja: 書き出す高さ (px)
                numberField(titleKey: "Export height (px)", value: $tuning.exportPixelHeight, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_export_pixel_height", minimum: 1)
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
                NavigationLink {
                    SampleRecapView(tuning: tuning)
                } label: {
                    // ja: 見本で振り返りを開く
                    Text("Open sample recap")
                }
                .accessibilityIdentifier("debug_open_sample_recap")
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

    /// 名前が titleKey の数の入力欄。format で value を文字にし、keyboardType のキーボードで入力を value に書き込み、identifier を accessibilityIdentifier にする。
    /// minimum より小さい入力は minimum にする (0 以下の枚数・秒数・ピクセル数では実測にならないため。間隔・秒数は 0 で「まとめない」「動きなし」を表せる)
    private func numberField<Format: ParseableFormatStyle>(
        titleKey: LocalizedStringKey,
        value: Binding<Format.FormatInput>,
        format: Format,
        keyboardType: UIKeyboardType,
        identifier: String,
        minimum: Format.FormatInput
    ) -> some View where Format.FormatOutput == String, Format.FormatInput: Comparable {
        LabeledContent(titleKey) {
            TextField(titleKey, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = tuningInputValue(value: $0, minimum: minimum) }), format: format)
                .keyboardType(keyboardType)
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
