import SwiftUI

/// 開発者メニュー。調整する値 (RecapTuning) を変えて端末に保存し、PCC の実測の画面と、見本の写真で作った振り返りと、振り返りが開くまでの時間を測る画面と、テスト用の写真を足す・消す画面と、地名の取得の実測の画面と、使えない時の表示を開く。hasDeveloperMenu が true のビルドでだけ、最初の画面から開ける
struct DeveloperMenuView: View {
    /// 編集中の調整する値。変えるたびに端末に保存する (既定と同じ値になった時は保存した値を消す)
    @State private var tuning = currentRecapTuning()
    /// 最後に保存できなかった時のエラーの説明。保存できている時は nil
    @State private var saveErrorDescription: String?
    /// 「使えない時の表示」で開いている、PCC を使えない理由のページの理由。開いていない時は nil
    @State private var presentedUnavailableReason: RecapUnavailableReason?
    /// 「使えない時の表示」で、写真へのアクセスが許可されていないことを知らせるアラートを出しているか
    @State private var isShowingPhotoAccessDenied = false

    /// 調整する値の全部の入力欄・既定に戻すボタン・PCC の実測の画面と見本の振り返りと開くまでの時間を測る画面とテスト用の写真の画面と地名の取得の実測の画面への入口と、使えない時の表示 (理由のページ・写真の許可のアラート) を開く入口を並べる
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
                // ja: 中身を見る写真の上限
                numberField(titleKey: "Photos to scan for content", value: $tuning.contentScanPhotoLimit, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_content_scan_photo_limit", minimum: 0)
                // ja: 中身を見る画像の長辺 (px)
                numberField(titleKey: "Content scan long edge (px)", value: $tuning.contentScanLongEdgePixels, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_content_scan_long_edge_pixels", minimum: 1)
                // ja: 似た写真とみなす近さ
                numberField(titleKey: "Similar photo distance", value: $tuning.similarPhotoDistance, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_similar_photo_distance", minimum: 0)
                // ja: 書類のような写真を外す
                Toggle("Exclude utility photos", isOn: $tuning.excludesUtilityPhotos)
                    .accessibilityIdentifier("debug_tuning_excludes_utility_photos")
                // ja: 端末の中で同時に調べる数
                numberField(titleKey: "Concurrent on-device scans", value: $tuning.concurrentScanCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_concurrent_scan_count", minimum: 1)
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
                // ja: 月ごとの写真の形
                Picker("Photos by month style", selection: $tuning.monthlyPhotoCountStyle) {
                    // ja: タイル
                    Text("Tiles").tag(MonthlyPhotoCountStyle.tiles)
                    // ja: 棒グラフ
                    Text("Bar chart").tag(MonthlyPhotoCountStyle.bars)
                }
                .accessibilityIdentifier("debug_tuning_monthly_photo_count_style")
                // ja: 音楽の音量 (0〜1)
                numberField(titleKey: "Music volume (0-1)", value: $tuning.musicVolume, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_music_volume", minimum: 0)
                // ja: 待つ間の写真の速さの秒数
                numberField(titleKey: "Waiting photo pace (s)", value: $tuning.waitingFlipSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_waiting_flip_seconds", minimum: 0)
                // ja: 待つ間の文を出しておく秒数
                numberField(titleKey: "Waiting message (s)", value: $tuning.waitingMessageSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_waiting_message_seconds", minimum: 0)
                // ja: 月ごとに出す場所の数
                numberField(titleKey: "Places per month", value: $tuning.placesPerMonth, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_places_per_month", minimum: 1)
                // ja: 座標を丸める桁 (小数点以下)
                numberField(titleKey: "Coordinate decimal digits", value: $tuning.coordinateDecimalDigits, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_coordinate_decimal_digits", minimum: 0)
                // ja: 同じ場所とみなす距離 (km)
                numberField(titleKey: "Same place distance (km)", value: $tuning.samePlaceDistanceKilometers, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_same_place_distance_kilometers", minimum: 0)
                // ja: 地図の 1 つの枠に入れる範囲の上限 (度)
                numberField(titleKey: "Map frame maximum span (°)", value: $tuning.placesMapMaximumSpanDegrees, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_places_map_maximum_span_degrees", minimum: 0)
                // 下限の 0.01: 同梱した陸地の形と座標の刻み (1/100 度)。0 では 1 つの街だけの年の範囲の幅が 0 になり、地図の座標を幅で割れない
                // ja: 地図の 1 つの枠の範囲の下限 (度)
                numberField(titleKey: "Map frame minimum span (°)", value: $tuning.placesMapMinimumSpanDegrees, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_places_map_minimum_span_degrees", minimum: recapMapSmallestSpanDegrees)
                // ja: 人のページに出す人数
                numberField(titleKey: "People on the page", value: $tuning.peopleCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_people_count", minimum: 1)
                // ja: 人として数える最少の枚数
                numberField(titleKey: "Minimum photos per person", value: $tuning.minimumPersonPhotoCount, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_minimum_person_photo_count", minimum: 1)
                // ja: 顔を調べる写真の上限
                numberField(titleKey: "Photos to scan for faces", value: $tuning.facePhotoLimit, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_face_photo_limit", minimum: 0)
                // ja: 束ねる顔の最小の大きさ (px)
                numberField(titleKey: "Minimum face size (px)", value: $tuning.minimumFaceSidePixels, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_minimum_face_side_pixels", minimum: 0)
                // ja: 同じ人とみなす近さ (-1〜1)
                numberField(titleKey: "Same face similarity (-1 to 1)", value: $tuning.sameFaceSimilarity, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_same_face_similarity", minimum: -1)
                // ja: 書き出す幅 (px)
                numberField(titleKey: "Export width (px)", value: $tuning.exportPixelWidth, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_export_pixel_width", minimum: 1)
                // ja: 動画の縦 (px)
                numberField(titleKey: "Video height (px)", value: $tuning.exportPixelHeight, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_export_pixel_height", minimum: 2)
                // ja: 動画の 1 秒あたりのコマ数
                numberField(titleKey: "Video frames per second", value: $tuning.videoFramesPerSecond, format: .number, keyboardType: .numberPad, identifier: "debug_tuning_video_frames_per_second", minimum: 1)
                // ja: 動画の終わりで音を小さくする秒数
                numberField(titleKey: "Video music fade out (s)", value: $tuning.videoMusicFadeOutSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_video_music_fade_out_seconds", minimum: 0)
                // ja: 動画の書き出しで入力を試し直す間隔 (ミリ秒)
                numberField(titleKey: "Video append retry (ms)", value: $tuning.videoAppendRetryMilliseconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_video_append_retry_milliseconds", minimum: 0)
                // ja: 動画の書き出しが止まったとみなす秒数
                numberField(titleKey: "Video stall limit (s)", value: $tuning.videoStallLimitSeconds, format: .number, keyboardType: .decimalPad, identifier: "debug_tuning_video_stall_limit_seconds", minimum: 1)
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
                NavigationLink {
                    RecapOpeningMeasurementView(tuning: tuning)
                } label: {
                    // ja: 開くまでの時間を測る
                    Text("Recap opening time")
                }
                .accessibilityIdentifier("debug_open_recap_opening_measurement")
                NavigationLink {
                    PlaceNameMeasurementView(tuning: tuning)
                } label: {
                    // ja: 地名の取得の実測
                    Text("Place name measurement")
                }
                .accessibilityIdentifier("debug_open_place_name_measurement")
                #if DEBUG
                NavigationLink {
                    TestPhotosView()
                } label: {
                    // ja: テスト用の写真
                    Text("Test photos")
                }
                .accessibilityIdentifier("debug_open_test_photos")
                #endif
            }
            Section {
                // ja: 対応していない端末
                Button("Device not eligible") { presentedUnavailableReason = .deviceNotEligible }
                    .accessibilityIdentifier("debug_show_unavailable_device_not_eligible")
                // ja: 上限に達した (解除の時刻あり)
                Button("Quota limit reached (with reset time)") {
                    // 3600: 解除の時刻を、今から 1 時間後という見分けやすい時刻にする
                    presentedUnavailableReason = .quotaLimitReached(resetDate: .now.addingTimeInterval(3600))
                }
                .accessibilityIdentifier("debug_show_unavailable_quota_with_reset_date")
                // ja: 上限に達した (解除の時刻なし)
                Button("Quota limit reached (no reset time)") { presentedUnavailableReason = .quotaLimitReached(resetDate: nil) }
                    .accessibilityIdentifier("debug_show_unavailable_quota_without_reset_date")
                // ja: 通信できない
                Button("Network failure") { presentedUnavailableReason = .networkFailure }
                    .accessibilityIdentifier("debug_show_unavailable_network_failure")
                // ja: 準備ができていない
                Button("System not ready") { presentedUnavailableReason = .systemNotReady }
                    .accessibilityIdentifier("debug_show_unavailable_system_not_ready")
                // ja: 受け付けられなかった
                Button("Service unavailable") { presentedUnavailableReason = .serviceUnavailable }
                    .accessibilityIdentifier("debug_show_unavailable_service_unavailable")
                // ja: 写真の許可が無い
                Button("Photo access denied") { isShowingPhotoAccessDenied = true }
                    .accessibilityIdentifier("debug_show_unavailable_photo_access_denied")
            } header: {
                // ja: 使えない時の表示
                Text("Unavailable screens")
            }
        }
        .fullScreenCover(isPresented: Binding(get: { presentedUnavailableReason != nil }, set: { if !$0 { presentedUnavailableReason = nil } })) {
            if let presentedUnavailableReason {
                // 本物の振り返りと同じ画面とページを、理由のページだけで開く
                RecapPlayerView(
                    pages: [RecapUnavailablePage(reason: presentedUnavailableReason)],
                    year: recapCalendar.component(.year, from: .now),
                    tuning: tuning,
                    onClose: { self.presentedUnavailableReason = nil },
                    onSelectYearHighlights: { _ in },
                    // 理由のページだけで開き、12 選の選び直しの画面を出さないため、読む写真が無い
                    loadSwapChoiceImage: { _ in nil }
                )
            }
        }
        .photoAccessDeniedAlert(isPresented: $isShowingPhotoAccessDenied)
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
