import FoundationModels
import Photos
import SwiftUI

/// 開発者メニューの「PCC の実測」の画面。振り返る年の写真を PCC に渡し、進み具合・集計・PCC の状態を出し、記録を JSON で書き出す
struct PCCMeasurementView: View {
    /// 実測の状態
    @State private var session = PCCMeasurementSession()

    /// 見本の切り替え・始める / やめるボタン・進み具合・PCC の状態・書き出しのボタンを並べる。画面を離れると実測をやめる
    var body: some View {
        Form {
            Section {
                // ja: 見本の写真を使う
                Toggle("Use sample photos", isOn: $session.usesSamplePhotos)
                    .disabled(session.isRunning)
                    .accessibilityIdentifier("debug_pcc_measurement_uses_sample_photos")
                // ja: 見本の評価を使う
                Toggle("Use sample evaluations", isOn: $session.usesSampleEvaluation)
                    .disabled(session.isRunning)
                    .accessibilityIdentifier("debug_pcc_measurement_uses_sample_evaluation")
                if session.isRunning {
                    // ja: やめる
                    Button("Stop", role: .destructive) {
                        session.stop()
                    }
                    .accessibilityIdentifier("debug_pcc_measurement_stop")
                } else {
                    // ja: 実測を始める
                    Button("Start measurement") {
                        session.start()
                    }
                    .accessibilityIdentifier("debug_pcc_measurement_start")
                }
            } footer: {
                // ja: 見本の写真は写真ライブラリを読まず
                //
                // 見本の評価は PCC を呼びません
                Text("Sample photos skip the photo library and sample evaluations skip PCC")
            }
            progressSection
            pccSection
            if let exportFileURL = session.exportFileURL {
                Section {
                    // ja: 記録を JSON で書き出す
                    ShareLink("Export record as JSON", item: exportFileURL)
                        .accessibilityIdentifier("debug_pcc_measurement_export")
                }
            }
            if let exportErrorDescription = session.exportErrorDescription {
                Section {
                    // ja: 記録を書き出せませんでした
                    Text("Could not write the record")
                        .foregroundStyle(.red)
                    Text(verbatim: exportErrorDescription)
                }
            }
        }
        // ja: PCC の実測
        .navigationTitle("PCC measurement")
        .onDisappear {
            session.stop()
        }
    }

    /// 何枚中の何枚目か・集計・最後のエラー・終わり方を出す欄
    private var progressSection: some View {
        let summary = summarize(results: session.results)
        return Section {
            // ja: 写真
            LabeledContent("Photos", value: "\(session.results.count) / \(session.candidateCount)")
                .accessibilityIdentifier("debug_pcc_measurement_progress")
            // ja: 通った回数
            LabeledContent("Succeeded", value: "\(summary.succeededCount)")
            // ja: 失敗した回数
            LabeledContent("Failed", value: "\(summary.failedCount)")
            // ja: 応答時間の中央値
            LabeledContent("Median response", value: secondsText(seconds: summary.medianResponseSeconds))
            // ja: 応答時間の最大
            LabeledContent("Max response", value: secondsText(seconds: summary.maxResponseSeconds))
            if let lastFailure = session.results.last(where: { $0.errorKind != nil }), let errorKind = lastFailure.errorKind {
                // ja: 最後のエラー
                LabeledContent("Last error") {
                    Text(verbatim: [errorKind.rawValue, lastFailure.errorDescription].compactMap { $0 }.joined(separator: "\n"))
                        .multilineTextAlignment(.trailing)
                }
            }
            if session.isPhotoAccessDenied {
                // ja: 写真へのアクセスが許可されていません
                Text("Photo access is not allowed")
                    .foregroundStyle(.red)
            }
            if let end = session.end {
                // ja: 終わり方
                LabeledContent("Result") {
                    switch end {
                    case .finished where session.hasNoPhotosInRecapYear:
                        // ja: 振り返る年の写真がありません
                        Text("No photos from the recap year")
                    case .finished:
                        // ja: すべて渡し終えた
                        Text("Finished")
                    case .quotaLimitReached(let resetDate):
                        if let resetDate {
                            // ja: 上限に達した (%@ に解除)
                            Text("Quota limit reached (resets \(resetDate.formatted(date: .abbreviated, time: .shortened)))")
                        } else {
                            // ja: 上限に達した
                            Text("Quota limit reached")
                        }
                    case .cancelled:
                        // ja: 途中でやめた
                        Text("Stopped")
                    }
                }
                .accessibilityIdentifier("debug_pcc_measurement_result")
            }
        } header: {
            // ja: 進み具合
            Text("Progress")
        }
    }

    /// PCC が使えるかと残りの枠を出す欄。見本の評価で実測した時と、まだ実測していない時は出さない (PCC のモデルを作らないため)
    @ViewBuilder private var pccSection: some View {
        if let pccAvailability = session.pccAvailability {
            Section {
                // ja: 使えるか
                LabeledContent("Availability") {
                    switch pccAvailability {
                    case .available:
                        // ja: 使える
                        Text("Available")
                    case .unavailable(let reason):
                        // ja: 使えない (%@)
                        Text("Unavailable (\(String(describing: reason)))")
                    }
                }
                if let pccQuotaUsage = session.pccQuotaUsage {
                    // ja: 残りの枠
                    LabeledContent("Quota") {
                        switch pccQuotaUsage.status {
                        case .belowLimit(let belowLimit) where belowLimit.isApproachingLimit:
                            // ja: 上限に近い
                            Text("Approaching limit")
                        case .belowLimit:
                            // ja: 上限まで余裕がある
                            Text("Below limit")
                        case .limitReached:
                            // ja: 上限に達した
                            Text("Quota limit reached")
                        @unknown default:
                            Text(verbatim: String(describing: pccQuotaUsage.status))
                        }
                    }
                    if let resetDate = pccQuotaUsage.resetDate {
                        // ja: 解除の時刻
                        LabeledContent("Resets at", value: resetDate.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            } header: {
                Text(verbatim: "PCC")
            }
        }
    }

    /// seconds 秒を小数第 2 位までの文字列にする。nil は「-」
    private func secondsText(seconds: Double?) -> String {
        seconds.map { "\($0.formatted(.number.precision(.fractionLength(2)))) s" } ?? "-"
    }
}

/// PCC の実測 1 回分の進み具合と結果。PCCMeasurementView が持ち、measurePCC が渡す結果をためる
@MainActor @Observable final class PCCMeasurementSession {
    /// 写真ライブラリの代わりに見本の画像を使うか
    var usesSamplePhotos = false
    /// PCC を呼ばずに見本の評価を返すか
    var usesSampleEvaluation = false
    /// 実測の途中か
    private(set) var isRunning = false
    /// PCC に渡す候補の枚数 (振り返る年の写真が「PCC に渡す候補の枚数」より少ない時はその枚数)
    private(set) var candidateCount = 0
    /// 写真 1 枚ごとの結果。届いた順
    private(set) var results: [PCCMeasurementPhotoResult] = []
    /// 実測の終わり方。実測の途中と、まだ実測していない時は nil
    private(set) var end: PCCMeasurementEnd?
    /// 写真へのアクセスが許可されなかったか
    private(set) var isPhotoAccessDenied = false
    /// 写真ライブラリから候補を取った時に、振り返る年に撮った写真が 1 枚も無かったか (見本の写真を使った時と、候補の枚数が 0 以下の時は false)
    private(set) var hasNoPhotosInRecapYear = false
    /// PCC が使えるか。見本の評価で実測した時と、まだ実測していない時は nil
    private(set) var pccAvailability: PrivateCloudComputeLanguageModel.Availability?
    /// PCC の残りの枠。見本の評価で実測した時と、まだ実測していない時は nil
    private(set) var pccQuotaUsage: PrivateCloudComputeLanguageModel.QuotaUsage?
    /// 書き出す JSON のファイル。実測が終わるまでと、書けなかった時は nil
    private(set) var exportFileURL: URL?
    /// JSON のファイルを書けなかった時のエラーの説明。書けた時と、実測が終わるまでは nil
    private(set) var exportErrorDescription: String?
    /// 実測を進めているタスク
    private var measurementTask: Task<Void, Never>?
    /// 見本の写真を使うかと候補の枚数から、候補の写真の識別子を返す処理。写真へのアクセスが許可されなかった時は nil。
    /// 本物は candidatePhotoIdentifiers(usesSamplePhotos:candidateCount:)、テストでは決まった結果を返す処理を渡す
    private let loadCandidatePhotoIdentifiers: (Bool, Int) async -> [String]?

    /// 写真ライブラリの識別子と長辺のピクセル数から写真の画像を読む処理 (見本の写真を使わない時に使う)。
    /// 本物は loadPhotoImage(localIdentifier:longEdgePixels:)、テストでは決まった振る舞いの処理を渡す
    private let loadLibraryPhotoImage: @Sendable (String, Int) async throws -> CGImage

    /// loadCandidatePhotoIdentifiers は候補の写真の識別子を返す処理、loadLibraryPhotoImage は写真の画像を読む処理
    /// (テストで写真ライブラリの代わりを渡すため、引数にしている)
    init(
        loadCandidatePhotoIdentifiers: @escaping (Bool, Int) async -> [String]? = { await candidatePhotoIdentifiers(usesSamplePhotos: $0, candidateCount: $1) },
        loadLibraryPhotoImage: @escaping @Sendable (String, Int) async throws -> CGImage = { try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1) }
    ) {
        self.loadCandidatePhotoIdentifiers = loadCandidatePhotoIdentifiers
        self.loadLibraryPhotoImage = loadLibraryPhotoImage
    }

    /// 実測を始め、実測を進めるタスクを返す (テストで終わりを待つため)。実測の途中の時は何もせず nil を返す。前の実測の結果は消す
    @discardableResult func start() -> Task<Void, Never>? {
        guard !isRunning else {
            return nil
        }
        let tuning = currentRecapTuning()
        let usesSamplePhotos = usesSamplePhotos
        let usesSampleEvaluation = usesSampleEvaluation
        let startedAt = Date()
        isRunning = true
        candidateCount = 0
        results = []
        end = nil
        isPhotoAccessDenied = false
        hasNoPhotosInRecapYear = false
        pccAvailability = nil
        pccQuotaUsage = nil
        exportFileURL = nil
        exportErrorDescription = nil
        measurementTask = Task {
            if !usesSampleEvaluation {
                readPCCStatus()
            }
            guard let photoIdentifiers = await loadCandidatePhotoIdentifiers(usesSamplePhotos, tuning.candidateCount) else {
                isPhotoAccessDenied = true
                isRunning = false
                return
            }
            candidateCount = photoIdentifiers.count
            hasNoPhotosInRecapYear = isPhotoLibraryEmptyInRecapYear(
                usesSamplePhotos: usesSamplePhotos,
                candidateCount: tuning.candidateCount,
                photoIdentifiers: photoIdentifiers
            )
            end = await measurePCC(
                photoIdentifiers: photoIdentifiers,
                tuning: tuning,
                loadImage: usesSamplePhotos
                    ? { @Sendable identifier, longEdgePixels in try sampleImage(sampleIdentifier: identifier, longEdgePixels: longEdgePixels) }
                    : loadLibraryPhotoImage,
                generate: usesSampleEvaluation
                    ? { @Sendable _, _ in samplePhotoEvaluationContent }
                    : { @Sendable image, instructions in try await generatePhotoEvaluationWithPrivateCloudCompute(image: image, instructions: instructions) },
                onResult: { await self.append(result: $0) }
            )
            if !usesSampleEvaluation {
                readPCCStatus()
            }
            do {
                exportFileURL = try writePCCMeasurementFile(
                    record: PCCMeasurementRecord(
                        startedAt: startedAt,
                        usesSamplePhotos: usesSamplePhotos,
                        usesSampleEvaluation: usesSampleEvaluation,
                        tuning: tuning,
                        deviceModel: deviceModelIdentifier(),
                        osVersion: UIDevice.current.systemVersion,
                        results: results.sorted { $0.order < $1.order }
                    ),
                    directory: FileManager.default.temporaryDirectory,
                    timeZone: .current
                )
            } catch {
                exportErrorDescription = String(describing: error)
            }
            isRunning = false
        }
        return measurementTask
    }

    /// 実測をやめる。進行中の呼び出しの結果は入れない。実測していない時は何もしない
    func stop() {
        measurementTask?.cancel()
    }

    /// result を結果に足す
    private func append(result: PCCMeasurementPhotoResult) {
        results.append(result)
    }

    /// PCC が使えるかと残りの枠を読み直す
    private func readPCCStatus() {
        let model = PrivateCloudComputeLanguageModel()
        pccAvailability = model.availability
        pccQuotaUsage = model.quotaUsage
    }
}

/// 写真ライブラリから候補を取った時に、振り返る年に撮った写真が 1 枚も無かったかを返す。
/// 見本の写真を使った時 (usesSamplePhotos) と、候補の枚数 (candidateCount) が 0 以下で 1 枚も取っていない時は false
nonisolated func isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: Bool, candidateCount: Int, photoIdentifiers: [String]) -> Bool {
    !usesSamplePhotos && candidateCount > 0 && photoIdentifiers.isEmpty
}

/// PCC に渡す候補の写真の識別子を返す。usesSamplePhotos の時は見本の識別子を candidateCount 個、
/// そうでない時は写真へのアクセスの許可を求め、振り返る年に撮った写真の識別子を新しい順に candidateCount 枚まで返す。許可されなかった時は nil。
/// requestAuthorization は許可を求めて許可の状態を返す処理 (本物は PHPhotoLibrary.requestAuthorization(for: .readWrite))、
/// loadRecapYearPhotoIdentifiers は枚数の上限から振り返る年の写真の識別子を返す処理 (本物は recapYearPhotoIdentifiers(year:calendar:limit:))。
/// テストで許可の状態と写真ライブラリの代わりを渡すため、引数にしている
func candidatePhotoIdentifiers(
    usesSamplePhotos: Bool,
    candidateCount: Int,
    requestAuthorization: () async -> PHAuthorizationStatus = { await PHPhotoLibrary.requestAuthorization(for: .readWrite) },
    loadRecapYearPhotoIdentifiers: (Int) -> [String] = { recapYearPhotoIdentifiers(year: currentRecapYear(), calendar: recapCalendar, limit: $0) }
) async -> [String]? {
    guard !usesSamplePhotos else {
        return samplePhotoIdentifiers(count: candidateCount)
    }
    switch await requestAuthorization() {
    case .authorized, .limited:
        return loadRecapYearPhotoIdentifiers(candidateCount)
    default:
        return nil
    }
}

/// record を JSON にして directory に pcc-<始めた日 (YYYY-MM-DD)>.json の名前で書き、そのファイルの URL を返す。
/// 始めた日は timeZone (端末のタイムゾーンを渡す) で数える。同じ名前のファイルは上書きする
nonisolated func writePCCMeasurementFile(record: PCCMeasurementRecord, directory: URL, timeZone: TimeZone) throws -> URL {
    let fileURL = directory.appending(path: "pcc-\(record.startedAt.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())).json")
    try pccMeasurementJSON(record: record).write(to: fileURL, options: .atomic)
    return fileURL
}

/// 端末の機種の識別子 (例: iPhone17,1。simulator では arm64 等の CPU の名前) を返す
nonisolated func deviceModelIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    return withUnsafeBytes(of: &systemInfo.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
}
