import SwiftUI

/// 開発者メニューの「開くまでの時間を測る」の画面。最初の画面と同じ RecapHomeView を、測るための RecapSources (recapOpeningMeasurementSources) と時刻の記録先で出し、
/// 「振り返りを見る」を押してから振り返りが開くまでの秒数と、段ごとの秒数と、顔を調べる処理の進み具合 (調べた枚数・1 枚あたりの秒数) を並べる。
/// 写真は見本か本物の写真ライブラリを選べ、PCC を呼ばずに見本の評価をすぐ返す切り替えがある。「測った評価を消す」で、評価の前の状態 (初めて開く時) から測り直せる。
/// 評価を消さずにもう一度押すと、保存してある評価で開く時を測れる
struct RecapOpeningMeasurementView: View {
    /// 振り返りに使う調整する値 (開発者メニューで編集中の値)
    let tuning: RecapTuning
    /// 本物の写真ライブラリを使うか (false は見本)。この画面を離れて戻っても同じ選択で開くよう UserDefaults に置く。
    /// 既定は false (simulator には今年の写真が無く、見本なら写真の許可を求めずにどの端末でも同じ写真で測れるため)
    @AppStorage("debug_recap_opening_measurement_uses_photo_library") private var usesPhotoLibrary = false
    /// PCC を呼ばずに見本の評価をすぐ返すか。既定は true (PCC の利用の上限を使わずに、PCC 以外の段を測るため)
    @AppStorage("debug_recap_opening_measurement_skips_pcc") private var skipsPCC = true
    /// 測るための評価の保存先の番号 (recapOpeningMeasurementStore(generation:usesPhotoLibrary:skipsPCC:))。「測った評価を消す」を押すたびに変え、RecapHomeView を作り直す (0: まだ一度も消していない時の番号)
    @AppStorage("debug_recap_opening_measurement_generation") private var generation = 0
    /// 段ごとの時刻の記録先。「振り返りを見る」を押すたびに前の記録を消して記録し直し、measurementSetting が変わったら新しくする
    @State private var recorder = RecapTimingRecorder()
    /// 振り返りを始める画面が、AI が写真を選ぶのを待つ間の画面を出しているか。出している間は選択と測った秒数を隠し、最初の画面と同じく待つ間の画面に画面を空ける
    @State private var isShowingWaiting = false

    /// 保存先の番号・写真の選択・PCC を呼ぶかの組。変わったら振り返りを始める画面と時刻の記録先を作り直す
    private var measurementSetting: String {
        "\(generation)-\(usesPhotoLibrary)-\(skipsPCC)"
    }

    /// 写真の選択・PCC を呼ばない切り替え・測った評価を消すボタン・測った秒数と、振り返りを始める画面。待つ間は振り返りを始める画面だけを出す
    var body: some View {
        VStack {
            if !isShowingWaiting {
                Form {
                    Section {
                        // ja: 写真
                        Picker("Photos", selection: $usesPhotoLibrary) {
                            // ja: 見本の写真
                            Text("Sample photos").tag(false)
                            // ja: 写真ライブラリ
                            Text("Photo library").tag(true)
                        }
                        .accessibilityIdentifier("debug_recap_opening_measurement_uses_photo_library")
                        // ja: PCC を呼ばずに見本の評価を返す
                        Toggle("Skip PCC (sample evaluations)", isOn: $skipsPCC)
                            .accessibilityIdentifier("debug_recap_opening_measurement_skips_pcc")
                        // ja: 測った評価を消す
                        Button("Delete measured evaluations", role: .destructive) {
                            generation = resetRecapOpeningMeasurementStores(generation: generation)
                        }
                        .accessibilityIdentifier("debug_recap_opening_measurement_delete_evaluations")
                    }
                    Section {
                        // 1: 測っている間も、終わった時刻と段の秒数が 1 秒ごとに見えるようにする間隔
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            timingRows(
                                snapshot: recorder.snapshot, faceScanIntervals: recorder.faceScanIntervals, peopleProgress: recorder.peopleProgress,
                                peoplePhotoCounts: recorder.peoplePhotoCounts)
                        }
                    } header: {
                        // ja: 測った秒数
                        Text("Measured seconds")
                    }
                }
            }
            RecapHomeView(
                sources: recapOpeningMeasurementSources(usesPhotoLibrary: usesPhotoLibrary, skipsPCC: skipsPCC, generation: generation, timingRecorder: recorder),
                year: recapCalendar.component(.year, from: .now),
                tuning: tuning,
                timingRecorder: recorder,
                isShowingWaiting: $isShowingWaiting
            )
            .padding()
            // 保存先と写真の選択を切り替えたら作り直し、「残りも選んでから見る」の表示を決め直させる。
            // 記録先を新しくした時も作り直し、作り直した画面が始めた顔を調べる処理を新しい記録先に記録させる
            .id("\(measurementSetting)-\(ObjectIdentifier(recorder).hashValue)")
            // 作り直す前の画面の振り返りを開く処理は、作り直した後もしばらく続いて時刻を記録するため、記録先も新しくして前の回の記録を混ぜない
            .onChange(of: measurementSetting) { recorder = RecapTimingRecorder() }
        }
        // ja: 開くまでの時間を測る
        .navigationTitle("Recap opening time")
    }

    /// snapshot の、押してから最初のページが出るまでの秒数・待つ間の画面が出るまでの秒数・待つ間の画面に写真を足した時刻と段ごとの秒数の行と、
    /// peopleProgress (顔を調べる処理の最後の進み具合) の、調べた枚数・調べ始めてからの秒数・1 枚あたりの秒数の行と、peoplePhotoCounts (最後に束ねた人ごとの写真の枚数) の行と、
    /// faceScanIntervals (顔を調べる処理の段。押す前に始めた分を含み、記録先を作ってからの秒数) の段ごとの秒数の行
    private func timingRows(
        snapshot: (openSeconds: Double?, waitingSeconds: Double?, intervals: [RecapStageInterval], waitingPhotoSeconds: [Double]), faceScanIntervals: [RecapStageInterval],
        peopleProgress: RecapPeopleProgress?, peoplePhotoCounts: [Int]?
    ) -> some View {
        // 8: 段ごとの行を、Form の行の中で詰まりすぎず 1 画面に収まるように離す間隔
        VStack(alignment: .leading, spacing: 8) {
            if let openSeconds = snapshot.openSeconds {
                // ja: 押してから開くまで: %@ 秒
                Text("Until opened: \(secondsText(seconds: openSeconds)) s")
                    .accessibilityIdentifier("debug_recap_opening_measurement_open_seconds")
            } else {
                // ja: まだ開いていない
                Text("Not opened yet")
                    .accessibilityIdentifier("debug_recap_opening_measurement_open_seconds")
            }
            if let waitingSeconds = snapshot.waitingSeconds {
                // ja: 押してから待つ間の画面まで: %@ 秒
                Text("Until waiting screen: \(secondsText(seconds: waitingSeconds)) s")
                    .accessibilityIdentifier("debug_recap_opening_measurement_waiting_seconds")
            }
            if !snapshot.waitingPhotoSeconds.isEmpty {
                // ja: 待つ間の写真を足した時刻: %@ 秒
                Text("Waiting photos added at: \(snapshot.waitingPhotoSeconds.map { secondsText(seconds: $0) }.joined(separator: ", ")) s")
                    .font(.footnote.monospacedDigit())
                    .accessibilityIdentifier("debug_recap_opening_measurement_waiting_photo_seconds")
            }
            if let peopleProgress {
                // ja: 顔を調べた写真: %1$lld / %2$lld 枚・%3$@ 秒・1 枚あたり %4$@ 秒
                Text(
                    "Face scan: \(peopleProgress.scannedPhotoCount) / \(peopleProgress.totalPhotoCount) photos, \(secondsText(seconds: peopleProgress.elapsedSeconds)) s, \(perPhotoSecondsText(progress: peopleProgress)) s per photo"
                )
                .font(.footnote.monospacedDigit())
                .accessibilityIdentifier("debug_recap_opening_measurement_people_progress")
                // ja: 調べられなかった写真: %lld 枚
                Text("Couldn't check: \(peopleProgress.failedPhotoCount) photos")
                    .font(.footnote.monospacedDigit())
                    .accessibilityIdentifier("debug_recap_opening_measurement_people_failed")
            }
            if let peoplePhotoCounts {
                // ja: 束ねた人: %1$lld 人 (写真 %2$@ 枚)
                Text("People grouped: \(peoplePhotoCounts.count) (\(peoplePhotoCounts.map(String.init).joined(separator: ", ")) photos)")
                    .font(.footnote.monospacedDigit())
                    .accessibilityIdentifier("debug_recap_opening_measurement_people_photo_counts")
            }
            stageTimingRows(intervals: snapshot.intervals)
            if !faceScanIntervals.isEmpty {
                // ja: 顔を調べる段 (この画面が出てからの秒数)
                Text("Face scan stages (seconds since this screen appeared)")
                    .font(.footnote)
                stageTimingRows(intervals: faceScanIntervals)
            }
        }
    }

    /// intervals を段ごとに集計した、実時間・合計・回数・最初に始めてから最後に終えるまでの秒数の行
    private func stageTimingRows(intervals: [RecapStageInterval]) -> some View {
        ForEach(recapStageTimings(intervals: intervals), id: \.stage) { timing in
            // ja: %1$@: 実時間 %2$@ 秒・合計 %3$@ 秒・%4$lld 回 (%5$@〜%6$@ 秒)
            Text(
                "\(stageName(stage: timing.stage)): wall \(secondsText(seconds: timing.wallSeconds)) s, total \(secondsText(seconds: timing.totalSeconds)) s, \(timing.count) times (\(secondsText(seconds: timing.firstStartSeconds))-\(secondsText(seconds: timing.lastEndSeconds)) s)"
            )
            .font(.footnote.monospacedDigit())
            .accessibilityIdentifier("debug_recap_opening_measurement_stage_\(timing.stage.rawValue)")
        }
    }

    /// seconds を小数点以下 2 桁の文字にする (0.01 秒: 段どうしの差を見分けられ、測るたびのばらつきより細かい桁)
    private func secondsText(seconds: Double) -> String {
        seconds.formatted(.number.precision(.fractionLength(2)))
    }

    /// progress の、調べ始めてからの秒数を調べた枚数で割った 1 枚あたりの秒数を、小数点以下 4 桁の文字にする (0.0001 秒: 1 枚あたり数ミリ秒〜数十ミリ秒の差を見分ける桁)
    private func perPhotoSecondsText(progress: RecapPeopleProgress) -> String {
        (progress.elapsedSeconds / Double(max(progress.scannedPhotoCount, 1))).formatted(.number.precision(.fractionLength(4)))
    }

    /// stage の、画面に出す名前
    private func stageName(stage: RecapStage) -> String {
        switch stage {
        // ja: 写真の許可
        case .photoAccess: String(localized: "Photo access")
        // ja: 写真の一覧
        case .photoList: String(localized: "Photo list")
        // ja: 候補を選ぶ
        case .candidateSelection: String(localized: "Candidate selection")
        // ja: 写真の中身を見る
        case .contentScan: String(localized: "Content scan")
        // ja: 候補の画像
        case .candidateImages: String(localized: "Candidate images")
        // ja: PCC の応答
        case .pccResponse: String(localized: "PCC response")
        // ja: ページの写真
        case .pagePhotos: String(localized: "Page photos")
        // ja: 場所
        case .places: String(localized: "Places")
        // ja: 人
        case .people: String(localized: "People")
        // ja: 顔を調べる写真を読む
        case .faceImage: String(localized: "Face image")
        // ja: 顔と目鼻を見つける
        case .faceLandmarks: String(localized: "Face landmarks")
        // ja: 顔の数値を求める
        case .faceFeatures: String(localized: "Face features")
        // ja: 保存した評価
        case .savedEvaluations: String(localized: "Saved evaluations")
        // ja: 残りの候補の決め直し
        case .remainingCandidates: String(localized: "Remaining candidates")
        }
    }
}
