import CoreGraphics
import Foundation
import Synchronization

/// 開発者メニューの「開くまでの時間を測る」で評価を置く、端末の一時ディレクトリの RecapOpeningMeasurement
nonisolated let recapOpeningMeasurementStoresDirectory = URL.temporaryDirectory.appending(path: "RecapOpeningMeasurement", directoryHint: .isDirectory)

/// 「開くまでの時間を測る」の評価の保存先。recapOpeningMeasurementStoresDirectory の下の generation の番号のディレクトリの、写真 (usesPhotoLibrary) と PCC を呼ぶか (skipsPCC) の組ごとのディレクトリ。
/// 「測った評価を消す」のたびに番号を変える (消す前に始めた評価がまだ書き込んでいても、消した後の測り直しに混ざらないようにするため)。
/// 組ごとに分けるのは、PCC を呼ばずに保存した見本の評価を、PCC を呼ぶ測り方で読んで評価を省かないようにするため
nonisolated func recapOpeningMeasurementStore(generation: Int, usesPhotoLibrary: Bool, skipsPCC: Bool) -> YearEvaluationsStore {
    YearEvaluationsStore(
        directory:
            recapOpeningMeasurementStoresDirectory
            .appending(path: String(generation), directoryHint: .isDirectory)
            .appending(path: "\(usesPhotoLibrary ? "library" : "sample")-\(skipsPCC ? "skips-pcc" : "calls-pcc")", directoryHint: .isDirectory)
    )
}

/// 「測った評価を消す」: generation より前の番号も含めて測るための評価をすべて消し、次に使う番号 (generation + 1) を返す。消すディレクトリが無い時も同じ番号を返す
nonisolated func resetRecapOpeningMeasurementStores(generation: Int) -> Int {
    try? FileManager.default.removeItem(at: recapOpeningMeasurementStoresDirectory)
    return generation + 1
}

/// 「開くまでの時間を測る」で写真ライブラリの写真から求めた結果を覚える置き場の組 (保存先の番号ごとに 1 組)
nonisolated struct RecapOpeningMeasurementMemories: Sendable {
    /// 写真の中身を見た結果
    let photoContentAnalyses = PhotoMemory<PhotoContentAnalysis>()
    /// 写真から見つけた顔。最初の画面が保存した顔を使わずに測るため、ファイルに保存しない置き場にする
    let faces = PhotoFacesStore(fileURL: nil)
}

/// 「開くまでの時間を測る」で写真ライブラリの写真から求めた結果を覚える置き場の組と、その組の保存先の番号。今の番号の 1 組だけを持つ
nonisolated private let recapOpeningMeasurementMemories = Mutex<(generation: Int, memories: RecapOpeningMeasurementMemories)?>(nil)

/// 「開くまでの時間を測る」で写真ライブラリの写真から求めた結果 (中身を見た結果と顔) を覚える置き場の組を返す。同じ generation には同じ組を、より新しい generation には新しい組を返して今の組にする。
/// 今の番号より古い generation (消す前に始めた処理) には、今の組を入れ替えない使い捨ての組を返す (測り直した回の置き場を作り直して、中身を見る段と顔を調べる段の秒数を大きくしないため)。
/// 最初の画面が覚えた結果 (RecapSources.live) と分け、「測った評価を消す」で番号を変えたら中身を見る段と顔を調べる段も初めて開く時から測り直すため
nonisolated func recapOpeningMeasurementMemories(generation: Int) -> RecapOpeningMeasurementMemories {
    recapOpeningMeasurementMemories.withLock { current in
        if let current, current.generation == generation {
            return current.memories
        }
        if let current, current.generation > generation {
            return RecapOpeningMeasurementMemories()
        }
        let memories = RecapOpeningMeasurementMemories()
        current = (generation, memories)
        return memories
    }
}

/// 「開くまでの時間を測る」で振り返りを開く時の RecapSources。
/// usesPhotoLibrary が true なら本物 (RecapSources.live) の写真ライブラリ・画像の読み出し・地名・顔の検出を、false なら見本 (sampleRecapSources の既定の枚数・モックの場所と人) を使う。
/// 評価は recapOpeningMeasurementStore(generation:usesPhotoLibrary:skipsPCC:) に保存する (本物の評価と混ぜず、消せば初めて開く時から測り直せるため)。
/// skipsPCC が true の時は PCC を呼ばずに見本の評価と 1 年のひとことを待たずに返し、PCC を使えるかの判定も「使える」にする
/// (PCC の応答は見本では測れないため、ほかの段だけを比べる。PCC の利用の上限も使わない)。
/// false の時は、本物を選べば PCC を呼び、見本を選べば見本の評価を sampleRecapEvaluationSeconds 待って返す。
/// 本物を選んだ時に差し替えるのは保存先・PCC・中身を見た結果と見つけた顔を覚える置き場 (recapOpeningMeasurementMemories(generation:)) だけで、写真の読み出し・中身を見る処理・地名・顔の検出は最初の画面と同じものを通る。
/// 見本を選んだ時は、写真の一覧・画像の読み出し・中身を見る処理・地名・顔の検出も見本 (sampleRecapSources) になる。
/// どちらでも、候補の選び方とページを作る処理は最初の画面と同じ RecapHomeView の処理を通る。
/// 本物を選んだ時は、顔を調べる写真 1 枚ごとの段の時間を timingRecorder に記録する
nonisolated func recapOpeningMeasurementSources(usesPhotoLibrary: Bool, skipsPCC: Bool, generation: Int, timingRecorder: RecapTimingRecorder) -> RecapSources {
    let base =
        usesPhotoLibrary
        ? RecapSources.live
        : sampleRecapSources(photoCount: sampleRecapDefaultPhotoCount, placeSet: .mock, unavailableReason: nil, generation: generation, rejectsSaving: false)
    let counter = SampleEvaluationCounter()
    return RecapSources(
        library: base.library,
        store: recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: usesPhotoLibrary, skipsPCC: skipsPCC),
        requestPhotoAccess: base.requestPhotoAccess,
        loadImage: base.loadImage,
        loadThumbnail: base.loadThumbnail,
        analyzePhoto: usesPhotoLibrary
            ? { @Sendable (assetLocalIdentifier: String, longEdgePixels: Int) async -> PhotoContentAnalysis? in
                await photoContentAnalysis(
                    assetLocalIdentifier: assetLocalIdentifier,
                    longEdgePixels: longEdgePixels,
                    memory: recapOpeningMeasurementMemories(generation: generation).photoContentAnalyses
                )
            }
            : base.analyzePhoto,
        generate: skipsPCC
            ? { @Sendable (_: CGImage, _: String) async throws -> PhotoEvaluationContent in sampleRecapEvaluationContent(order: counter.next()) }
            : base.generate,
        generateYearComment: skipsPCC ? { @Sendable (_: String, _: String) async throws -> String in sampleRecapYearComment } : base.generateYearComment,
        unavailableReason: skipsPCC ? { @Sendable () -> RecapUnavailableReason? in nil } : base.unavailableReason,
        placeName: base.placeName,
        loadLandRings: base.loadLandRings,
        detectFaces: usesPhotoLibrary
            ? { @Sendable (assetLocalIdentifier: String, gateLongEdgePixels: Int) async throws -> [DetectedFace] in
                try await libraryPhotoFaces(
                    assetLocalIdentifier: assetLocalIdentifier,
                    gateLongEdgePixels: gateLongEdgePixels,
                    model: RecapSources.faceModel,
                    store: recapOpeningMeasurementMemories(generation: generation).faces,
                    loadImage: base.loadImage,
                    loadThumbnail: base.loadThumbnail,
                    timingRecorder: timingRecorder
                )
            }
            : base.detectFaces,
        photoFacesStore: usesPhotoLibrary ? recapOpeningMeasurementMemories(generation: generation).faces : base.photoFacesStore,
        loadFaceImage: base.loadFaceImage
    )
}
