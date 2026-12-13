import CoreGraphics
import Photos
import SwiftUI

/// 振り返りを作る流れが使う相手。アプリは本物 (写真ライブラリ・PCC・端末の中の保存先) を、開発者メニューは見本を渡す。
/// 差し替えるのは写真・写真の中身を見る処理・PCC・保存先・PCC を使えるかの判定と地名を求める処理と顔を見つける処理だけで、流れ (RecapHomeView と evaluateRecap) は同じものを通す
nonisolated struct RecapSources: Sendable {
    /// 写真の情報を読む相手
    let library: any PhotoLibrary
    /// 評価の保存先
    let store: YearEvaluationsStore
    /// 写真へのアクセスの許可を求める。許可の結果は library.access() で読む
    let requestPhotoAccess: @Sendable () async -> Void
    /// 識別子と長辺のピクセル数から写真の画像を読む
    let loadImage: @Sendable (String, Int) async throws -> CGImage
    /// 識別子と長辺のピクセル数から、写真の縮めた画像を、元の写真のデータ全体を読まずに読む (待つ間の画面が流す写真に使う)
    let loadThumbnail: @Sendable (String, Int) async throws -> CGImage
    /// 識別子の写真を長辺のピクセル数で読み、中身 (写りの点と画像の特徴の数値) を端末の中で見る。読めない・見られない時は nil
    let analyzePhoto: @Sendable (String, Int) async -> PhotoContentAnalysis?
    /// 画像と指示文から評価の中身を書かせる
    let generate: @Sendable (CGImage, String) async throws -> PhotoEvaluationContent
    /// 12 選の賞の名前と講評の文と指示文から、1 年のひとことを書かせる
    let generateYearComment: @Sendable (String, String) async throws -> String
    /// PCC を今使えない理由。使える時は nil
    let unavailableReason: @Sendable () -> RecapUnavailableReason?
    /// 丸めた座標から地名 (市区町村) を求める。求められない時は nil
    let placeName: @Sendable (RoundedCoordinate) async -> String?
    /// 行った場所のページの地図に描く陸地の形を読む。読めない時は nil (地図なしでページを出す)
    let loadLandRings: @Sendable () async -> [LandRing]?
    /// 写真ライブラリの識別子の写真から、顔と人を見分けるための顔の数値を端末の中で求める。2 つ目の値は、顔があるかを先に見る小さい画像の長辺 (RecapTuning.faceGateLongEdgePixels)。調べ損ねた写真 (読めない・顔のモデルや Vision が失敗した) は投げる
    let detectFaces: @Sendable (String, Int) async throws -> [DetectedFace]
    /// detectFaces が調べた結果を覚える置き場。顔を調べ始める前に今の写真に合わせて整え (古い結果を捨て)、調べている間と調べ終えた時に保存する
    let photoFacesStore: PhotoFacesStore
    /// 顔が写っている写真から、その顔を丸に入れるために切り抜く。読めない時は nil
    let loadFaceImage: @Sendable (DetectedFace) async -> CGImage?

    /// アプリが動いている間に Apple の地図のサービスから求めた地名 (live の placeName が使う)
    private static let appleMapsPlaceNameMemory = PlaceNameMemory()
    /// アプリが動いている間に見た写真の中身 (live の analyzePhoto が使う)
    private static let photoContentAnalysisMemory = PhotoMemory<PhotoContentAnalysis>()
    /// 写真から見つけた顔を端末に保存する置き場 (live の detectFaces と photoFacesStore が使う)。次にアプリを開いた時と、調べている途中で写真が増えて調べ直す時に、調べ終えた写真を調べ直さないために使う
    static let livePhotoFacesStore = PhotoFacesStore.applicationSupport()
    /// アプリに同梱した顔のモデル (live の detectFaces と、開発者メニューの「開くまでの時間を測る」が使う。読み込みは最初に顔を調べる時に 1 回だけ)
    static let faceModel = SFaceModel()

    /// アプリが使う本物
    static let live = RecapSources(
        library: PhotoKitLibrary(),
        store: .applicationSupport(),
        requestPhotoAccess: { _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite) },
        loadImage: { try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1) },
        loadThumbnail: { try await loadPhotoThumbnail(localIdentifier: $0, longEdgePixels: $1) },
        analyzePhoto: { await photoContentAnalysis(assetLocalIdentifier: $0, longEdgePixels: $1, memory: RecapSources.photoContentAnalysisMemory) },
        generate: { try await generatePhotoEvaluationWithPrivateCloudCompute(image: $0, instructions: $1) },
        generateYearComment: { try await generateYearCommentWithPrivateCloudCompute(prompt: $0, instructions: $1) },
        unavailableReason: { privateCloudComputeUnavailableReason() },
        placeName: { await RecapSources.appleMapsPlaceNameMemory.name(coordinate: $0) { await cityNameWithAppleMaps(coordinate: $0) } },
        loadLandRings: { bundledLandRings() },
        detectFaces: {
            try await libraryPhotoFaces(
                assetLocalIdentifier: $0, gateLongEdgePixels: $1, model: RecapSources.faceModel, store: RecapSources.livePhotoFacesStore,
                loadImage: { try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1) },
                loadThumbnail: { try await loadPhotoThumbnail(localIdentifier: $0, longEdgePixels: $1) })
        },
        photoFacesStore: RecapSources.livePhotoFacesStore,
        loadFaceImage: { face in
            guard let image = try? await loadPhotoImage(localIdentifier: face.assetLocalIdentifier, longEdgePixels: facePhotoLongEdgePixels) else { return nil }
            return croppedFaceImage(image: image, face: face)
        }
    )
}

/// ページに描く写真を読む時の長辺のピクセル数。
/// 1024: ページ 5 のいちばん大きい写真 (画面の幅の 57%) を、幅 440 ポイント・3 倍の画面 (iPhone の Pro Max) で描くと約 750 ピクセルになり、それを下回らない大きさ。PCC に渡す画像の長辺の既定と同じ
nonisolated let recapPagePhotoLongEdgePixels = 1024

/// 写真ライブラリの assetLocalIdentifier の写真を loadImage (識別子と長辺のピクセル数から画像を読む) で長辺 facePhotoLongEdgePixels で読み、model で顔を見つけて返す。
/// gateLongEdgePixels が 1 以上で facePhotoLongEdgePixels より小さい時は、その前に loadThumbnail (写真ライブラリが持つ縮めた画像を読む) で長辺およそ gateLongEdgePixels の画像を読み、
/// 顔の枠が 1 つも無ければ長辺 facePhotoLongEdgePixels では読まずに空を返す (縮めた画像を読めない時と、縮めた画像で顔の枠を探せなかった時は、先に見ずに長辺 facePhotoLongEdgePixels で調べる)。
/// store に覚えていればそれを返し、無ければ調べて store に覚える (store を今の写真に合わせて整える前は覚えない)。
/// 読めない時 (取り消された時を含む) と顔を調べ損ねた時は投げ、store には覚えない (次に頼まれた時に調べ直すため。投げた写真の枚数は loadRecapPeople が数える)。
/// timingRecorder がある時は、写真 1 枚ごとの段 (小さい画像を読む・顔があるかを見る・写真を読む・顔と目鼻を見つける・顔の数値を求める) の時間を記録する (開発者メニューの「開くまでの時間を測る」)
nonisolated func libraryPhotoFaces(
    assetLocalIdentifier: String,
    gateLongEdgePixels: Int,
    model: SFaceModel,
    store: PhotoFacesStore,
    loadImage: @Sendable (String, Int) async throws -> CGImage,
    loadThumbnail: @Sendable (String, Int) async throws -> CGImage,
    timingRecorder: RecapTimingRecorder? = nil
) async throws -> [DetectedFace] {
    try await store.faces(assetLocalIdentifier: assetLocalIdentifier) { identifier in
        // 縮めた画像を読めない時と、縮めた画像で顔の枠を探せなかった時は、先に見るのをやめて長辺 facePhotoLongEdgePixels で調べる (先に見るのは近道で、失敗で人を落とさないため)
        if gateLongEdgePixels > 0, gateLongEdgePixels < facePhotoLongEdgePixels,
            let gateImage = try? await measured(recorder: timingRecorder, stage: .faceGateImage, operation: { try await loadThumbnail(identifier, gateLongEdgePixels) }),
            (try? await measured(recorder: timingRecorder, stage: .faceGate) { try await imageHasFaceRectangle(image: gateImage) }) == false
        {
            return []
        }
        return try await detectFaces(
            image: try await measured(recorder: timingRecorder, stage: .faceImage) { try await loadImage(identifier, facePhotoLongEdgePixels) },
            assetLocalIdentifier: identifier, model: model, timingRecorder: timingRecorder)
    }
}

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
    /// 行った場所のページに並べる地名。振り返りを開く時に 1 回だけ求め、開いている間は使い回す (端末には保存しない)
    let places: [RecapPlace]
    /// 行った場所のページに描く地図。振り返りを開く時に 1 回だけ端末の中で作り、開いている間は使い回す (端末には保存しない)。陸地の形を読めない時は nil
    let placesMap: RecapPlacesMap?
    /// 一緒に写った人が空でも人のページを出すか。顔を調べ終える前に開いた時は true (開いた後にページの数を変えないため。RecapPlayerView)。
    /// 人のページに並べる人は、開いている間も調べ進む RecapPeopleScan の途中の結果を読む
    let keepsPeoplePage: Bool
}

/// 振り返りを始める画面の中身。「振り返りを見る」で、評価が保存されていない年は候補を PCC で評価してから、保存されている年はすぐに振り返りを開く。
/// 評価の間は、評価を始めてから振り返りが開くまで待つ間の画面 (RecapWaitingView。枚数の数字は出さない) と「やめる」を出し、やめた時はそこまでの評価で振り返りを開く。評価していない候補が残る時は「残りの写真からも選ぶ」を出す。
/// 待つ間は isShowingWaiting を true にする (呼び出し側はほかの表示を隠し、待つ間の画面に場所を空ける)。
/// 最初の画面 (RootView) は sources に RecapSources.live を、開発者メニューは見本を渡す
struct RecapHomeView: View {
    /// 写真・PCC・保存先
    let sources: RecapSources
    /// 振り返る年
    let year: Int
    /// 調整する値
    let tuning: RecapTuning
    /// 「振り返りを見る」を押してから開くまでの段ごとの時刻を記録する先。開発者メニューの「開くまでの時間を測る」だけが渡し、最初の画面は記録しない (nil)
    var timingRecorder: RecapTimingRecorder?
    /// 待つ間の画面を出しているか。この画面が書き、呼び出し側が読む
    @Binding var isShowingWaiting: Bool
    /// 写真の許可を求めているか、写真を読み出しているか、評価が終わってページを作っているか
    @State private var isLoadingRecap = false
    /// 評価の進み具合 (評価を保存した枚数, 候補の枚数)。評価を始めてから振り返りを開くまで (評価が終わって写真を読む間を含む) の間だけ値があり、それ以外は nil
    @State private var evaluationProgress: (evaluatedCount: Int, candidateCount: Int)?
    /// 進めている評価。「やめる」で取り消す
    @State private var evaluationTask: Task<RecapEvaluationResult, any Error>?
    /// 評価を始めた時に待つ間の画面のために先に読んだ小さい写真と、評価で PCC に渡すために読んだ写真のうち、新しく読んだ recapWaitingImageLimit 枚。待つ間の画面に流す。評価を始めるたびに空にする
    @State private var waitingImages: [CGImage] = []
    /// 振り返りを開く間に進めている、行った場所の地名を求める処理。画面が消えたら取り消す
    @State private var placesTask: Task<(places: [RecapPlace], map: RecapPlacesMap?), Never>?
    /// 一緒に写った人を求める処理と、その途中と最後の結果。この画面が出た時 (写真へのアクセスが許可されていれば) と、許可されて写真を読み出した直後に始め、振り返りを開いている間と閉じた後も続ける
    @State private var peopleScan = RecapPeopleScan()
    /// 開いている振り返りの読み直し。重なった読み直しのうち最後のものだけを反映する
    @State private var reloadApplier = LatestReloadApplier()
    /// この画面が出ているか。評価の後に、画面を離れていた時は振り返りを開かないために見る
    @State private var isOnScreen = false
    /// 評価していない候補が残っているか。「残りの写真からも選ぶ」を出すかを決める
    @State private var hasRemainingCandidates = false
    /// 「残りの写真からも選ぶ」を出すかを決め直した回数。重なった決め直しのうち最後のものを見分けるために使う
    @State private var remainingCandidatesRefreshCount = 0
    /// 開いている振り返り。開いていない時は nil
    @State private var openedRecap: OpenedRecap?
    /// 1 年のひとことを書かせる依頼。書かせるのは同時に 1 回だけにする
    @State private var yearCommentRequester = YearCommentRequester()
    /// 写真へのアクセスが許可されず振り返りを作れないことを知らせているか
    @State private var isShowingPhotoAccessDenied = false
    /// 評価を保存できず評価を止めた時の、保存先が投げたエラーの説明。止めたことを知らせていない時は nil
    @State private var evaluationSaveErrorDescription: String?

    /// 評価の間は待つ間の画面と「やめる」を、それ以外は「振り返りを見る」と「残りの写真からも選ぶ」を出す
    var body: some View {
        Group {
            if let evaluationProgress {
                RecapWaitingView(
                    progress: recapWaitingProgress(evaluatedCount: evaluationProgress.evaluatedCount, candidateCount: evaluationProgress.candidateCount),
                    images: waitingImages,
                    flipSeconds: tuning.waitingFlipSeconds,
                    messageSeconds: tuning.waitingMessageSeconds,
                    isFinished: evaluationTask == nil,
                    onStop: { evaluationTask?.cancel() }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onAppear { timingRecorder?.markWaitingShown() }
            } else {
                // 12: 「振り返りを見る」と「残りの写真からも選ぶ」を 1 つのまとまりに見せる間隔の見当
                VStack(spacing: 12) {
                    Button {
                        Task { await openRecap(continuesEvaluation: false) }
                    } label: {
                        Group {
                            if isLoadingRecap {
                                ProgressView()
                                    .tint(RecapColor.white.color)
                            } else {
                                // ja: 振り返りを見る
                                Text("Start recap")
                            }
                        }
                        .modifier(RecapCapsuleButtonLabel(style: .filled))
                    }
                    .disabled(isLoadingRecap)
                    .accessibilityIdentifier("open_recap")
                    // 最初の画面の束が積み終わる頃に弾んで現れ、少し脈打つ (recapHomeLaunchButtonMotionSeconds より後は 1 倍で止まるため、それより後は描き直さない)
                    .modifier(RecapHomeLaunchButtonMotion())
                    if hasRemainingCandidates {
                        Button {
                            Task { await openRecap(continuesEvaluation: true) }
                        } label: {
                            // ja: 残りの写真からも選ぶ
                            Text("Pick from more photos")
                                .modifier(RecapCapsuleButtonLabel(style: .outlined))
                        }
                        .disabled(!isContinueEvaluationEnabled(isLoadingRecap: isLoadingRecap, isRequestingYearComment: yearCommentRequester.isRequesting))
                        .accessibilityIdentifier("recap_continue_evaluation")
                    }
                }
            }
        }
        // 振り返りを開く間は決め直さず、開き始めた時に途中の決め直しを取り消す (写真の中身を見る処理が、開く処理と写真の読み出し・Vision を取り合わないため)。
        // 開き終えた時 (開けなかった時・画面を離れた時を含む) に決め直す。評価した回は開く処理が覚えた中身の結果を使い、
        // 評価を保存済みで開いた回 (開く処理は中身を見ない) は、開いた後に振り返りの再生と並んで中身を見る
        .task(id: isLoadingRecap) {
            guard !isLoadingRecap else { return }
            await refreshRemainingCandidates()
        }
        .onChange(of: evaluationProgress == nil) { _, isNotEvaluating in
            isShowingWaiting = !isNotEvaluating
        }
        .onAppear {
            isOnScreen = true
        }
        // 写真へのアクセスが許可されていれば、「振り返りを見る」を押す前から顔を調べ始める (人のページの番までに人を見つけておくため。issue #110)。
        // 許可を求めるダイアログは出さない (許可がまだの時は、「振り返りを見る」で許可されて写真を読み出した直後に始める)
        .task {
            guard let photos = await loadRecapPhotos(library: sources.library, year: year, calendar: recapCalendar) else { return }
            startPeopleScan(photos: photos)
        }
        // 画面が消えたら (開発者メニューへ進んだ時・見本で作り直した時を含む)、進めている評価を取り消す。画面を離れている間は進み具合と「やめる」が見えず止められないため。
        // 戻った時は、評価を 1 枚以上保存していれば「残りの写真からも選ぶ」、1 枚も保存していなければ「振り返りを見る」で評価し直せる
        .onDisappear {
            isOnScreen = false
            evaluationTask?.cancel()
            placesTask?.cancel()
            // 振り返りを開いている間は止めない (全画面の振り返りを出した時にこの画面の onDisappear が呼ばれても、人のページを埋めるまで続けるため)。
            // それ以外で画面を離れた時 (開発者メニューへ進んだ時) は止める (開発者メニューの測る処理と端末の資源を取り合わないため)。戻った時に .task が調べ直す (調べ終えた写真の顔は覚えていて読み直さない)
            if openedRecap == nil {
                peopleScan.stop()
            }
        }
        .photoAccessDeniedAlert(isPresented: $isShowingPhotoAccessDenied)
        // ja: 評価を保存できませんでした
        .alert("Couldn't save evaluations", isPresented: Binding(get: { evaluationSaveErrorDescription != nil }, set: { if !$0 { evaluationSaveErrorDescription = nil } })) {
            // ja: OK
            Button("OK", role: .cancel) {}
                .accessibilityIdentifier("recap_save_failed_ok")
        } message: {
            Text(verbatim: evaluationSaveErrorDescription ?? "")
        }
        .fullScreenCover(isPresented: Binding(get: { openedRecap != nil }, set: { if !$0 { closeRecap() } })) {
            if let openedRecap {
                RecapPlayerView(
                    pages: recapPages(
                        year: year,
                        photos: openedRecap.photos,
                        calendar: recapCalendar,
                        yearEvaluations: openedRecap.yearEvaluations,
                        unavailableReason: openedRecap.unavailableReason,
                        photoImages: openedRecap.photoImages,
                        places: openedRecap.places,
                        placesMap: openedRecap.placesMap,
                        people: peopleScan.people,
                        keepsPeoplePage: openedRecap.keepsPeoplePage,
                        tuning: tuning
                    ),
                    year: year,
                    tuning: tuning,
                    onClose: { closeRecap() },
                    onSelectYearHighlights: { assetLocalIdentifiers in
                        Task { await saveYearHighlights(assetLocalIdentifiers: assetLocalIdentifiers) }
                    },
                    loadSwapChoiceImage: { [sources] assetLocalIdentifier in
                        await loadRecapSwapChoiceImage(assetLocalIdentifier: assetLocalIdentifier, loadImage: sources.loadImage)
                    }
                )
                // 開いた時刻は、ページの並びを作って最初のページを画面に出した時にする (openedRecap を書いた時ではなく、利用者に見えた時を測るため)
                .onAppear { timingRecorder?.markOpened() }
            }
        }
    }

    /// 写真へのアクセスの許可を求め、許可されたら振り返りを開く。許可されない時は理由を知らせる。
    /// continuesEvaluation が false で評価が保存されている年は、評価せずに開く。そうでない時は、PCC を使えれば評価していない候補を評価してから開き、使えなければ理由を添えて開く。
    /// 評価を保存できずに止めた時は開かず、この画面に留まって保存できなかったことをアラートで知らせる。
    /// 行った場所は、写真を読み出したらすぐ (評価を待たずに) 求め始め、開かずに終わる時は取り消す。
    /// 一緒に写った人は、写真を読み出したら peopleScan で調べ始め (この画面が出た時から調べていれば続け)、開かずに終わっても止めない。
    /// 待たずに開き、開いている振り返りの人のページは、調べ進むにつれて peopleScan の途中の結果で描き直す (顔を調べる時間が開くまでの時間の大半を占めたため。issue #75・#110)。
    /// 評価で PCC に渡すために読んだ画像は imageMemory に覚え、同じ大きさで描くページの写真に使い回す
    private func openRecap(continuesEvaluation: Bool) async {
        isLoadingRecap = true
        // 待つ間の画面は、評価が終わってから振り返りを開くまで (写真・地名・顔を読む間) も出し続ける (最初の画面に一瞬戻らないようにするため)
        defer {
            isLoadingRecap = false
            evaluationProgress = nil
            // 待つ間の画面に流した写真は、振り返りを開いた後は使わないため手放す (PCC に渡す大きさの画像を最大 recapWaitingImageLimit 枚持ち続けないため)
            waitingImages = []
        }
        timingRecorder?.start()
        await measured(recorder: timingRecorder, stage: .photoAccess) { await sources.requestPhotoAccess() }
        guard
            let photos = await measured(recorder: timingRecorder, stage: .photoList, operation: { await loadRecapPhotos(library: sources.library, year: year, calendar: recapCalendar) })
        else {
            isShowingPhotoAccessDenied = true
            return
        }
        // 写真へのアクセスを許可された直後のために、ここでも顔を調べ始める (この画面が出た時から同じ写真で調べていれば何もしない)
        if isOnScreen {
            startPeopleScan(photos: photos)
        }
        // 地名の問い合わせは、評価とページの写真を読むのを待たずに始める (順に待つと、その分だけ振り返りが開くのが遅れるため)。
        // 別のタスクにするのは、画面が消えた時と開かずに終わる時にこれだけを取り消すため (開く処理の全体を取り消すと、保存した評価の読み出しまで取り消すことになる)
        let places = Task { [sources, year, tuning, timingRecorder] in
            await measured(recorder: timingRecorder, stage: .places) {
                (
                    places: await loadRecapPlaces(photos: photos, year: year, calendar: recapCalendar, tuning: tuning, placeName: sources.placeName),
                    map: await loadRecapPlacesMap(photos: photos, year: year, calendar: recapCalendar, tuning: tuning, loadLandRings: sources.loadLandRings)
                )
            }
        }
        placesTask = places
        // 写真の許可と読み出しを待つ間に画面を離れた時は、画面が消えた時の取り消し (onDisappear) がまだ作っていないタスクに届かないため、ここで取り消す
        if !isOnScreen {
            places.cancel()
        }
        defer {
            places.cancel()
            placesTask = nil
        }
        let imageMemory = PhotoMemory<CGImage>()
        if await measured(
            recorder: timingRecorder,
            stage: .savedEvaluations,
            operation: {
                // 数えるのは写真ライブラリにある写真の評価だけ (保存した写真が全部消された時は、評価してから開き直すため)
                let libraryAssetLocalIdentifiers = Set(photos.map(\.localIdentifier))
                return opensRecapWithoutEvaluation(
                    continuesEvaluation: continuesEvaluation,
                    savedEvaluationCount: await loadOrResetYearEvaluations().evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) }.count
                )
            }
        ) {
            await open(photos: photos, unavailableReason: nil, places: places, imageMemory: imageMemory)
            return
        }
        if let unavailableReason = sources.unavailableReason() {
            await open(photos: photos, unavailableReason: unavailableReason, places: places, imageMemory: imageMemory)
            return
        }
        // 写真の許可と読み出しを待つ間に画面を離れた時は評価を始めない (始めた評価は、画面の外では進み具合も「やめる」も見えず止められないため)
        guard isOnScreen else { return }
        do throws(RecapEvaluationSaveError) {
            try await open(
                photos: photos,
                unavailableReason: await evaluate(photos: photos, imageMemory: imageMemory)?.unavailableReason,
                places: places,
                imageMemory: imageMemory,
                evaluationFinishedDate: .now
            )
        } catch {
            evaluationSaveErrorDescription = error.underlying.localizedDescription
        }
    }

    /// photos から loadRecapCandidates で候補を選び (写真の中身を端末の中で見る)、そのうち評価していないものを PCC で評価し、終わり方を返す。候補を選び始めた時から進み具合 (evaluationProgress) を出す (消すのは振り返りを開き終えた openRecap)。
    /// 評価を「やめる」で取り消せるよう、評価は別のタスクで進め、このタスクは取り消さない (やめた後もページを作って開くため)。保存してある評価を読めない時は nil を返す。
    /// 評価を保存できずに止めた時は、evaluateRecap が投げた RecapEvaluationSaveError を投げる。PCC に渡すために読んだ画像は imageMemory に覚える。
    /// 評価と並べて、待つ間の画面のためだけに小さい写真を数枚読んで流し (loadRecapWaitingPreviewImages)、評価が終わった時と、評価を「やめる」で取り消した時に読むのをやめる
    private func evaluate(photos: [LibraryPhoto], imageMemory: PhotoMemory<CGImage>) async throws(RecapEvaluationSaveError) -> RecapEvaluationResult? {
        evaluationProgress = (0, 0)
        waitingImages = []
        // 候補の画像は、写真の中身を見る段の後に PCC の応答を待ちながら 1 枚ずつ届くため、それまでの間も違う写真を流せるよう先に読む
        let previewTask = Task { [sources, tuning] in
            await loadRecapWaitingPreviewImages(photos: photos, excludesScreenshots: tuning.excludesScreenshots, loadThumbnail: sources.loadThumbnail) { image in
                await MainActor.run {
                    // 取り消した後 (評価が終わった後) に届いた写真は、空にした並びや次の回の並びに混ぜない
                    guard !Task.isCancelled else { return }
                    waitingImages = recapWaitingImages(image: image, images: waitingImages)
                    timingRecorder?.markWaitingPhotoAdded()
                }
            }
        }
        let task = recapEvaluationTask(previewTask: previewTask) { [sources, year, tuning, timingRecorder] in
            try await evaluateRecap(
                photos: photos,
                candidateAssetLocalIdentifiers: await loadRecapCandidates(
                    photos: photos,
                    year: year,
                    calendar: recapCalendar,
                    tuning: tuning,
                    analyze: sources.analyzePhoto,
                    recorder: timingRecorder
                ),
                year: year,
                calendar: recapCalendar,
                tuning: tuning,
                store: sources.store,
                loadImage: { identifier, longEdgePixels in
                    let image = try await measured(recorder: timingRecorder, stage: .candidateImages) {
                        try await imageMemory.value(assetLocalIdentifier: identifier, longEdgePixels: longEdgePixels, load: sources.loadImage)
                    }
                    await MainActor.run {
                        waitingImages = recapWaitingImages(image: image, images: waitingImages)
                        timingRecorder?.markWaitingPhotoAdded()
                    }
                    return image
                },
                generate: { image, instructions in
                    try await measured(recorder: timingRecorder, stage: .pccResponse) { try await sources.generate(image, instructions) }
                },
                generateYearComment: { prompt, instructions in
                    try await measured(recorder: timingRecorder, stage: .pccResponse) { try await sources.generateYearComment(prompt, instructions) }
                },
                now: { .now },
                onProgress: { evaluatedCount, candidateCount in
                    await MainActor.run { evaluationProgress = (evaluatedCount, candidateCount) }
                }
            )
        }
        evaluationTask = task
        defer { evaluationTask = nil }
        do {
            return try await task.value
        } catch let error as RecapEvaluationSaveError {
            throw error
        } catch {
            return nil
        }
    }

    /// 保存してある評価を読み、ページに描く写真を読んで、places (行った場所と、その地図) を待ち、振り返りを開く。一緒に写った人 (peopleScan) は待たず、開く時に 1 人も決まっていなければ人のページを探している間の絵で開く。unavailableReason は PCC を使えなかった理由で、ある時は写真を描くページを出さないため写真を読まない。
    /// 行った場所は unavailableReason によらず開くたびに 1 度求め、丸めた座標を sources.placeName (アプリでは Apple の地図のサービス。アプリが動いている間に求めた地名は PlaceNameMemory が覚えていて問い合わせない) へ送る。求めた地名は端末に保存しない。
    /// 一緒に写った人は unavailableReason によらず、peopleScan が sources.detectFaces (アプリでは端末の中の Vision と同梱した顔のモデル。写真から見つけた顔は sources.photoFacesStore が端末の中に保存していて、写真が変わらない限り調べ直さない) で求める。顔の数値と切り抜きは端末の外へ送らない。
    /// 開いた後に、1 年のひとことが今の 12 選のものでなければ書かせる (開くのを待たせない)。
    /// 読んでいる間 (評価の間を含む) に画面を離れた時は開かない (画面に出ていない所から全画面の振り返りを出さないため)
    /// ページに描く写真は、評価で同じ大きさに読んだ画像が imageMemory にあればそれを使い、無ければ読む
    /// 評価してから開く時は、評価が終わった時刻 evaluationFinishedDate から recapWaitingFinishSeconds 経つまで開かない (待つ間の画面の「できた！」の締めの動きを見せてから振り返りへつなぐため)。PCC を使えずに終わった時 (unavailableReason がある時) は待たない
    private func open(
        photos: [LibraryPhoto],
        unavailableReason: RecapUnavailableReason?,
        places: Task<(places: [RecapPlace], map: RecapPlacesMap?), Never>,
        imageMemory: PhotoMemory<CGImage>,
        evaluationFinishedDate: Date? = nil
    ) async {
        let yearEvaluations = await measured(recorder: timingRecorder, stage: .savedEvaluations) { await loadOrResetYearEvaluations() }
        let photoImages = await loadRecapPhotoImages(
            photos: photos,
            calendar: recapCalendar,
            yearEvaluations: yearEvaluations,
            unavailableReason: unavailableReason,
            tuning: tuning,
            excluding: [],
            loadImage: { [sources, timingRecorder] identifier, longEdgePixels in
                try await measured(recorder: timingRecorder, stage: .pagePhotos) {
                    try await imageMemory.value(assetLocalIdentifier: identifier, longEdgePixels: longEdgePixels, load: sources.loadImage)
                }
            }
        )
        let openedPlaces = await places.value
        // PCC を使えずに終わった時は「できた！」を見せる間を置かず、理由のページをすぐ開く
        if let evaluationFinishedDate, unavailableReason == nil {
            try? await Task.sleep(for: .seconds(max(recapWaitingFinishSeconds - Date.now.timeIntervalSince(evaluationFinishedDate), 0)))
        }
        // 確かめるのは書く直前 (上の await の間に画面を離れることがあるため)。画面を離れて地名を取り消した回は、戻っていても場所のページが欠けるため開かない
        let opening = recapOpeningAfterLoading(isOnScreen: isOnScreen, unavailableReason: unavailableReason)
        guard opening.opens, !places.isCancelled else { return }
        openedRecap = OpenedRecap(
            photos: photos,
            yearEvaluations: yearEvaluations,
            unavailableReason: unavailableReason,
            photoImages: photoImages,
            places: openedPlaces.places,
            placesMap: openedPlaces.map,
            keepsPeoplePage: !peopleScan.isFinished
        )
        guard opening.requestsYearComment else { return }
        // ひとことは待たずに書かせる (書かせている間も「振り返りを見る」を押せるようにするため。同時に 1 回だけにするのは YearCommentRequester)
        Task { await requestYearCommentIfNeeded() }
    }

    /// 開いている振り返りを閉じる。一緒に写った人を求める処理は止めない (次に開いた時に人が揃っているようにするため)
    private func closeRecap() {
        openedRecap = nil
    }

    /// photos (振り返る年の写真) の顔を、今の調整する値で peopleScan に調べさせる (同じ写真と値で調べていれば続ける)
    private func startPeopleScan(photos: [LibraryPhoto]) {
        peopleScan.start(
            photos: photos, year: year, tuning: tuning, detectFaces: sources.detectFaces, photoFacesStore: sources.photoFacesStore, loadFaceImage: sources.loadFaceImage,
            timingRecorder: timingRecorder)
    }

    /// 12 選の並びを assetLocalIdentifiers にして保存し、開いている振り返りに反映する。並びが変わって 1 年のひとことが今の 12 選のものでなくなったら書かせ直す
    private func saveYearHighlights(assetLocalIdentifiers: [String]) async {
        guard (try? await sources.store.save(selectedHighlightAssetLocalIdentifiers: assetLocalIdentifiers, year: year)) == true else { return }
        await reloadOpenedRecap()
        await requestYearCommentIfNeeded()
    }

    /// 開いている振り返りの評価を保存先から読み直す。足りない写真 (入れ替えで初めて出る写真) があれば読む
    /// 読み直しが重なった時は、最後に始めた読み直しの結果だけを反映する (遅れて終わった古い読み直しが、新しい 12 選を古い 12 選で上書きしないため)
    private func reloadOpenedRecap() async {
        guard let photos = openedRecap?.photos else { return }
        await reloadApplier.reload {
            let yearEvaluations = await loadOrResetYearEvaluations()
            return (
                yearEvaluations: yearEvaluations,
                missingImages: await loadRecapPhotoImages(
                    photos: photos,
                    calendar: recapCalendar,
                    yearEvaluations: yearEvaluations,
                    unavailableReason: openedRecap?.unavailableReason,
                    tuning: tuning,
                    excluding: Set(openedRecap?.photoImages.keys.map { $0 } ?? []),
                    loadImage: sources.loadImage
                )
            )
        } apply: { reloaded in
            openedRecap?.yearEvaluations = reloaded.yearEvaluations
            openedRecap?.photoImages.merge(reloaded.missingImages) { current, _ in current }
        }
    }

    /// 開いている振り返りの 1 年のひとことが今の 12 選のものでなければ、PCC に書かせて保存し、振り返りに反映する (同時に 1 回だけ。YearCommentRequester)。
    /// 今の PCC を使えない理由から書かせに行かないと決まる時 (requestsYearComment) は何もしない
    private func requestYearCommentIfNeeded() async {
        guard requestsYearComment(currentUnavailableReason: sources.unavailableReason()) else { return }
        await yearCommentRequester.requestIfNeeded(
            year: year,
            tuning: tuning,
            store: sources.store,
            generateYearComment: sources.generateYearComment,
            now: { .now },
            current: {
                openedRecap.map {
                    (
                        highlights: libraryYearHighlights(photos: $0.photos, yearEvaluations: $0.yearEvaluations, highlightCount: tuning.highlightCount),
                        yearComment: $0.yearEvaluations.yearComment
                    )
                }
            },
            onSaved: { await reloadOpenedRecap() }
        )
    }

    /// 写真へのアクセスが既にある時だけ写真を読み、評価していない候補が残っているかを決め直す。許可を求めるダイアログは出さない。
    /// 評価が 1 枚も無い年は、候補を選ばずに (写真の中身を見ずに) 「残りの写真からも選ぶ」を出さないと決める。
    /// 決め直しが重なった時は、最後に始めた決め直しの結果だけを反映する (評価が変わる前に読んだ評価で遅れて終わった回が、新しい結果を上書きしないため)。
    /// 取り消された回も反映しない (取り消しで中身を見ていない写真がある候補で決めないため)
    private func refreshRemainingCandidates() async {
        remainingCandidatesRefreshCount += 1
        let refresh = remainingCandidatesRefreshCount
        await measured(recorder: timingRecorder, stage: .remainingCandidates) {
            guard let photos = await loadRecapPhotos(library: sources.library, year: year, calendar: recapCalendar) else { return }
            let yearEvaluations = await loadOrResetYearEvaluations()
            let candidateAssetLocalIdentifiers =
                yearEvaluations.evaluations.isEmpty
                ? []
                : await loadRecapCandidates(
                    photos: photos,
                    year: year,
                    calendar: recapCalendar,
                    tuning: tuning,
                    analyze: sources.analyzePhoto,
                    recorder: nil
                )
            guard refresh == remainingCandidatesRefreshCount, !Task.isCancelled else { return }
            hasRemainingCandidates = hasRemainingRecapCandidates(candidateAssetLocalIdentifiers: candidateAssetLocalIdentifiers, yearEvaluations: yearEvaluations)
        }
    }

    /// year の保存してある評価を返す。読めないファイルは消して作り直す (loadYearEvaluationsResettingUnreadable)
    private func loadOrResetYearEvaluations() async -> YearEvaluations {
        await loadYearEvaluationsResettingUnreadable(store: sources.store, year: year)
    }
}

/// 「振り返りを見る」の現れる動き。画面が見え始めた時刻 (recapHomeLaunchStartDate) からの秒数で recapHomeLaunchButtonScale の倍率を掛ける。
/// 見え始める前は動きの初めの倍率で止めておき、動きが終わった後 (recapHomeLaunchButtonMotionSeconds より後) と動きを控える設定の時は描き直さない
struct RecapHomeLaunchButtonMotion: ViewModifier {
    /// 画面が見え始めた時刻。見え始める前は nil
    @State private var appearedDate: Date?
    /// 動きが終わったか
    @State private var isFinished = false
    /// 端末の「視差効果を減らす」の設定
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// アプリが前に出ているか
    @Environment(\.scenePhase) private var scenePhase

    /// 時計に合わせて倍率を掛け、動きが終わる時刻に描き直しを止める
    func body(content: Content) -> some View {
        TimelineView(.animation(paused: reducesMotion || isFinished || appearedDate == nil)) { context in
            content.scaleEffect(
                recapHomeLaunchButtonScale(elapsedSeconds: appearedDate.map { context.date.timeIntervalSince($0) } ?? 0, reducesMotion: reducesMotion)
            )
        }
        .onChange(of: scenePhase, initial: true) { _, scenePhase in
            appearedDate = recapHomeLaunchStartDate(current: appearedDate, scenePhase: scenePhase, now: .now)
        }
        .task(id: appearedDate) {
            guard let appearedDate else { return }
            // 取り消された時 (動きの途中で画面を離れた時) は、終わっていないので書かない
            guard (try? await Task.sleep(for: .seconds(max(recapHomeLaunchButtonMotionSeconds - Date.now.timeIntervalSince(appearedDate), 0)))) != nil else { return }
            isFinished = true
        }
    }
}
