import CoreGraphics
import Photos
import SwiftUI

/// 振り返りを作る流れが使う相手。アプリは本物 (写真ライブラリ・PCC・端末の中の保存先) を、開発者メニューは見本を渡す。
/// 差し替えるのは写真・PCC・保存先と PCC を使えるかの判定だけで、流れ (RecapHomeView と evaluateRecap) は同じものを通す
nonisolated struct RecapSources: Sendable {
    /// 写真の情報を読む相手
    let library: any PhotoLibrary
    /// 評価の保存先
    let store: YearEvaluationsStore
    /// 写真へのアクセスの許可を求める。許可の結果は library.access() で読む
    let requestPhotoAccess: @Sendable () async -> Void
    /// 識別子と長辺のピクセル数から写真の画像を読む
    let loadImage: @Sendable (String, Int) async throws -> CGImage
    /// 画像と指示文から評価の中身を書かせる
    let generate: @Sendable (CGImage, String) async throws -> PhotoEvaluationContent
    /// 12 選の賞の名前と講評の文と指示文から、1 年のひとことを書かせる
    let generateYearComment: @Sendable (String, String) async throws -> String
    /// PCC を今使えない理由。使える時は nil
    let unavailableReason: @Sendable () -> RecapUnavailableReason?

    /// アプリが使う本物
    static let live = RecapSources(
        library: PhotoKitLibrary(),
        store: .applicationSupport(),
        requestPhotoAccess: { _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite) },
        loadImage: { try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1) },
        generate: { try await generatePhotoEvaluationWithPrivateCloudCompute(image: $0, instructions: $1) },
        generateYearComment: { try await generateYearCommentWithPrivateCloudCompute(prompt: $0, instructions: $1) },
        unavailableReason: { privateCloudComputeUnavailableReason() }
    )
}

/// ページに描く写真を読む時の長辺のピクセル数。
/// 1024: ページ 5 のいちばん大きい写真 (画面の幅の 57%) を、幅 440 ポイント・3 倍の画面 (iPhone の Pro Max) で描くと約 750 ピクセルになり、それを下回らない大きさ。PCC に渡す画像の長辺の既定と同じ
nonisolated let recapPagePhotoLongEdgePixels = 1024

/// 開いている振り返りの元になる値。ページの並びは recapPages でこの値から作る
struct OpenedRecap {
    /// 写真ライブラリにある振り返る年の写真
    let photos: [LibraryPhoto]
    /// 保存してある評価・12 選の並び・1 年のひとこと
    var yearEvaluations: YearEvaluations
    /// PCC を使えなかった理由。使えた時は nil
    let unavailableReason: RecapUnavailableReason?
    /// 写真ライブラリの識別子ごとの、ページに描く写真
    var photoImages: [String: CGImage]
}

/// 振り返りを始める画面の中身。「振り返りを見る」で、評価が保存されていない年は候補を PCC で評価してから、保存されている年はすぐに振り返りを開く。
/// 評価の間は何枚中の何枚目かと「やめる」を出し、やめた時はそこまでの評価で振り返りを開く。評価していない候補が残る時は「続きを評価する」を出す。
/// 最初の画面 (RootView) は sources に RecapSources.live を、開発者メニューは見本を渡す
struct RecapHomeView: View {
    /// 写真・PCC・保存先
    let sources: RecapSources
    /// 振り返る年
    let year: Int
    /// 調整する値
    let tuning: RecapTuning
    /// 写真の許可を求めているか、写真を読み出しているか、評価が終わってページを作っているか
    @State private var isLoadingRecap = false
    /// 評価の進み具合 (評価を保存した枚数, 候補の枚数)。評価していない時は nil
    @State private var evaluationProgress: (evaluatedCount: Int, candidateCount: Int)?
    /// 進めている評価。「やめる」で取り消す
    @State private var evaluationTask: Task<RecapEvaluationResult, any Error>?
    /// 評価していない候補が残っているか。「続きを評価する」を出すかを決める
    @State private var hasRemainingCandidates = false
    /// 開いている振り返り。開いていない時は nil
    @State private var openedRecap: OpenedRecap?
    /// 1 年のひとことを書かせているか。書かせるのは同時に 1 回だけにする
    @State private var isRequestingYearComment = false
    /// 写真へのアクセスが許可されず振り返りを作れないことを知らせているか
    @State private var isShowingPhotoAccessDenied = false
    /// 設定アプリを開く
    @Environment(\.openURL) private var openURL

    /// 評価の間は進み具合と「やめる」を、それ以外は「振り返りを見る」と「続きを評価する」を出す
    var body: some View {
        Group {
            if let evaluationProgress {
                // 16: 進み具合の文・線・「やめる」を 1 つのまとまりに見せる間隔の見当
                VStack(spacing: 16) {
                    // ja: AI が写真を選んでいます
                    Text("AI is picking your photos")
                        .font(.headline)
                    ProgressView(value: Double(evaluationProgress.evaluatedCount), total: Double(max(evaluationProgress.candidateCount, 1)))
                    // ja: %2$lld 枚中 %1$lld 枚
                    Text("\(evaluationProgress.evaluatedCount) of \(evaluationProgress.candidateCount)")
                        .monospacedDigit()
                        .accessibilityIdentifier("recap_evaluation_progress")
                    // ja: やめる
                    Button("Stop", role: .cancel) {
                        evaluationTask?.cancel()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("recap_stop_evaluation")
                }
                .padding()
            } else {
                // 12: 「振り返りを見る」と「続きを評価する」を 1 つのまとまりに見せる間隔の見当
                VStack(spacing: 12) {
                    Button {
                        Task { await openRecap(continuesEvaluation: false) }
                    } label: {
                        if isLoadingRecap {
                            ProgressView()
                        } else {
                            // ja: 振り返りを見る
                            Text("Start recap")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle)
                    .controlSize(.large)
                    .disabled(isLoadingRecap)
                    .accessibilityIdentifier("open_recap")
                    if hasRemainingCandidates {
                        Button {
                            Task { await openRecap(continuesEvaluation: true) }
                        } label: {
                            // ja: 続きを評価する
                            Text("Evaluate the rest")
                        }
                        .buttonStyle(.bordered)
                        // 1 年のひとことを書かせている間に評価を終えると、評価の流れもひとことを書かせて同時に 2 回になるため、書かせ終えるまで押せなくする
                        .disabled(isLoadingRecap || isRequestingYearComment)
                        .accessibilityIdentifier("recap_continue_evaluation")
                    }
                }
            }
        }
        .task {
            await refreshRemainingCandidates()
        }
        // 画面が消えたら (開発者メニューの見本で作り直した時を含む)、進めている評価を取り消す。消えた画面の進み具合と「やめる」は二度と出ないため
        .onDisappear {
            evaluationTask?.cancel()
        }
        // ja: 写真へのアクセスが許可されていません
        .alert("Photo access is off", isPresented: $isShowingPhotoAccessDenied) {
            // ja: 設定を開く
            Button("Open Settings") {
                if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    openURL(settingsURL)
                }
            }
            // ja: キャンセル
            Button("Cancel", role: .cancel) {}
        } message: {
            // ja: 振り返りを作るには設定アプリで写真へのアクセスを許可してください
            Text("Allow photo access in Settings to make your recap")
        }
        .fullScreenCover(isPresented: Binding(get: { openedRecap != nil }, set: { if !$0 { openedRecap = nil } })) {
            if let openedRecap {
                RecapPlayerView(
                    pages: recapPages(
                        year: year,
                        photos: openedRecap.photos,
                        calendar: recapCalendar,
                        yearEvaluations: openedRecap.yearEvaluations,
                        unavailableReason: openedRecap.unavailableReason,
                        photoImages: openedRecap.photoImages,
                        tuning: tuning
                    ),
                    tuning: tuning,
                    onClose: { self.openedRecap = nil },
                    onSelectYearHighlights: { assetLocalIdentifiers in
                        Task { await saveYearHighlights(assetLocalIdentifiers: assetLocalIdentifiers) }
                    }
                )
            }
        }
    }

    /// 写真へのアクセスの許可を求め、許可されたら振り返りを開く。許可されない時は理由を知らせる。
    /// continuesEvaluation が false で評価が保存されている年は、評価せずに開く。そうでない時は、PCC を使えれば評価していない候補を評価してから開き、使えなければ理由を添えて開く
    private func openRecap(continuesEvaluation: Bool) async {
        isLoadingRecap = true
        defer { isLoadingRecap = false }
        await sources.requestPhotoAccess()
        guard let photos = await loadRecapPhotos(library: sources.library, year: year, calendar: recapCalendar) else {
            isShowingPhotoAccessDenied = true
            return
        }
        if !continuesEvaluation, !(await loadOrResetYearEvaluations().evaluations.isEmpty) {
            await open(photos: photos, unavailableReason: nil)
            return
        }
        if let unavailableReason = sources.unavailableReason() {
            await open(photos: photos, unavailableReason: unavailableReason)
            return
        }
        await open(photos: photos, unavailableReason: await evaluate(photos: photos)?.unavailableReason)
    }

    /// photos から選んだ候補のうち評価していないものを PCC で評価し、終わり方を返す。評価の間は進み具合を出す。
    /// 評価を「やめる」で取り消せるよう、評価は別のタスクで進め、このタスクは取り消さない (やめた後もページを作って開くため)。保存してある評価を読めない時は nil を返す
    private func evaluate(photos: [LibraryPhoto]) async -> RecapEvaluationResult? {
        evaluationProgress = (0, 0)
        defer { evaluationProgress = nil }
        let task = Task { [sources, year, tuning] in
            try await evaluateRecap(
                photos: photos,
                year: year,
                calendar: recapCalendar,
                tuning: tuning,
                store: sources.store,
                loadImage: sources.loadImage,
                generate: sources.generate,
                generateYearComment: sources.generateYearComment,
                now: { .now },
                onProgress: { evaluatedCount, candidateCount in
                    await MainActor.run { evaluationProgress = (evaluatedCount, candidateCount) }
                }
            )
        }
        evaluationTask = task
        defer { evaluationTask = nil }
        return try? await task.value
    }

    /// 保存してある評価を読み、ページに描く写真を読んで、振り返りを開く。unavailableReason は PCC を使えなかった理由。
    /// 開いた後に、1 年のひとことが今の 12 選のものでなければ書かせる。「続きを評価する」を出すかも決め直す
    private func open(photos: [LibraryPhoto], unavailableReason: RecapUnavailableReason?) async {
        let yearEvaluations = await loadOrResetYearEvaluations()
        openedRecap = OpenedRecap(
            photos: photos,
            yearEvaluations: yearEvaluations,
            unavailableReason: unavailableReason,
            photoImages: await loadRecapPhotoImages(photos: photos, yearEvaluations: yearEvaluations, excluding: [])
        )
        hasRemainingCandidates = hasRemainingCandidates(photos: photos, yearEvaluations: yearEvaluations)
        await requestYearCommentIfNeeded()
    }

    /// 12 選の並びを assetLocalIdentifiers にして保存し、開いている振り返りに反映する。並びが変わって 1 年のひとことが今の 12 選のものでなくなったら書かせ直す
    private func saveYearHighlights(assetLocalIdentifiers: [String]) async {
        guard (try? await sources.store.save(selectedHighlightAssetLocalIdentifiers: assetLocalIdentifiers, year: year)) == true else { return }
        await reloadOpenedRecap()
        await requestYearCommentIfNeeded()
    }

    /// 開いている振り返りの評価を保存先から読み直す。足りない写真 (入れ替えで初めて出る写真) があれば読む
    private func reloadOpenedRecap() async {
        guard let photos = openedRecap?.photos else { return }
        let yearEvaluations = await loadOrResetYearEvaluations()
        let missingImages = await loadRecapPhotoImages(photos: photos, yearEvaluations: yearEvaluations, excluding: Set(openedRecap?.photoImages.keys.map { $0 } ?? []))
        openedRecap?.yearEvaluations = yearEvaluations
        openedRecap?.photoImages.merge(missingImages) { current, _ in current }
    }

    /// 開いている振り返りの 1 年のひとことが今の 12 選のものでなければ、PCC に書かせて保存し、振り返りに反映する。
    /// 書かせている間は新しく頼まない (同時に 1 回だけ)。書かせ終えた時に 12 選が変わっていて、書かせられた時は、もう一度確かめる。書かせられなかった時はひとこと無しのままにする
    private func requestYearCommentIfNeeded() async {
        guard !isRequestingYearComment, let openedRecap else { return }
        let libraryAssetLocalIdentifiers = Set(openedRecap.photos.map(\.localIdentifier))
        let highlights = yearHighlights(
            evaluations: openedRecap.yearEvaluations.evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) },
            selectedAssetLocalIdentifiers: openedRecap.yearEvaluations.selectedHighlightAssetLocalIdentifiers,
            highlightCount: tuning.highlightCount
        )
        guard !highlights.isEmpty, !isYearCommentCurrent(yearComment: openedRecap.yearEvaluations.yearComment, highlights: highlights) else { return }
        isRequestingYearComment = true
        guard
            await requestYearComment(
                highlights: highlights,
                year: year,
                tuning: tuning,
                store: sources.store,
                requestedAt: .now,
                generateYearComment: sources.generateYearComment
            ) != nil
        else {
            isRequestingYearComment = false
            return
        }
        isRequestingYearComment = false
        await reloadOpenedRecap()
        await requestYearCommentIfNeeded()
    }

    /// 写真へのアクセスが既にある時だけ写真を読み、評価していない候補が残っているかを決め直す。許可を求めるダイアログは出さない
    private func refreshRemainingCandidates() async {
        guard let photos = await loadRecapPhotos(library: sources.library, year: year, calendar: recapCalendar) else { return }
        hasRemainingCandidates = hasRemainingCandidates(photos: photos, yearEvaluations: await loadOrResetYearEvaluations())
    }

    /// photos から選んだ候補のうち、yearEvaluations に評価が無いものが残っていて、かつ評価が 1 枚以上ある (一度は評価を始めた) 時に true
    private func hasRemainingCandidates(photos: [LibraryPhoto], yearEvaluations: YearEvaluations) -> Bool {
        let evaluatedIdentifiers = Set(yearEvaluations.evaluations.map(\.assetLocalIdentifier))
        return !yearEvaluations.evaluations.isEmpty
            && selectCandidates(photos: photos, tuning: tuning, year: year, calendar: recapCalendar).contains { !evaluatedIdentifiers.contains($0) }
    }

    /// year の保存してある評価を返す。読めないファイル (評価に撮った日時を足す前の形で保存したファイルを含む) は消して、評価が 0 件の一覧を返す
    /// (公開の前で、読めないファイルは作り直してよいため。issue #28 の「やること」1)
    private func loadOrResetYearEvaluations() async -> YearEvaluations {
        do {
            return try await sources.store.load(year: year)
        } catch {
            try? await sources.store.delete(year: year)
            return YearEvaluations(year: year, evaluations: [])
        }
    }

    /// ページに描く写真 (recapPhotoAssetLocalIdentifiers) のうち excluding に無いものを読み、識別子ごとに返す。読めなかった写真は入れない
    private func loadRecapPhotoImages(photos: [LibraryPhoto], yearEvaluations: YearEvaluations, excluding: Set<String>) async -> [String: CGImage] {
        var photoImages: [String: CGImage] = [:]
        for assetLocalIdentifier in recapPhotoAssetLocalIdentifiers(photos: photos, calendar: recapCalendar, yearEvaluations: yearEvaluations, tuning: tuning).subtracting(excluding) {
            photoImages[assetLocalIdentifier] = try? await sources.loadImage(assetLocalIdentifier, recapPagePhotoLongEdgePixels)
        }
        return photoImages
    }
}
