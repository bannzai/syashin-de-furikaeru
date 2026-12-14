import CoreGraphics
import Foundation
import ImageIO
import Synchronization

/// 開発者メニューの見本の評価で、1 枚の評価を返すまで待つ秒数。
/// 0.5: 見本の候補 (60 枚) を評価し終えるまで 30 秒ほどかかり、リモートの simulator の操作でも評価の途中で「やめる」を押せる長さ
nonisolated let sampleRecapEvaluationSeconds = 0.5

/// 開発者メニューの見本で「顔をゆっくり調べる」を選んだ時に、1 枚の顔を返すまで待つ秒数。
/// 1.0: 同時に 4 枚 (RecapTuning.standard) 調べて 1 秒に 4 枚ほど進み、既定の枚数の見本 (約 1,500 枚) を調べ終えるまで 6 分ほどかかるため、人のページが出ている間に枚数と人が変わる様子を見られる長さ
nonisolated let sampleRecapSlowFaceCheckSeconds = 1.0

/// 開発者メニューの見本の 1 年のひとこと
nonisolated let sampleRecapYearComment = "寄り道と夜更かしで出来た 1 年。予定どおりの写真は 1 枚もないのに全部ちゃんと楽しそう。"

/// 開発者メニューで振り返りを見本で開く時の RecapSources。写真ライブラリは photoCount 枚の写真がある SampleRecapPhotoLibrary、写真はアプリに同梱した見本の写真 (sampleRecapPhotoImage)、
/// PCC の代わりに決まった評価と 1 年のひとことを返し、評価は sampleRecapStore(generation:) に保存する (本物の評価と混ぜないため)。
/// unavailableReason を渡すと、PCC をその理由で使えないものとして扱う (使えるかの判定がその理由を返し、1 年のひとことを頼むと失敗する)。
/// 写真には placeSet の位置を付け、地名は Apple の地図のサービスの代わりに placeSet の見本の地名を返す (通信しない)。
/// rejectsSaving が true の時は、評価を書き込めない保存先 (sampleRecapUnwritableStore()) を使う (評価を保存できなかった時の流れを確かめるため)。
/// 写真の中身は、Vision で見る代わりに見本の写真の番号から決めた結果 (sampleRecapPhotoContentAnalysis) を返す。
/// 顔は、写真の中身を読む代わりに peopleSet の見本の顔 (sampleRecapFaces) を返し、切り抜きの代わりに描いた見本の顔 (sampleRecapFaceImage) を返す。既定はモックの 6 人。
/// faceCheckSeconds は、1 枚の顔を返すまで待つ秒数 (調べている途中の人のページを確かめるため。既定は待たない)
nonisolated func sampleRecapSources(
    photoCount: Int,
    placeSet: SampleRecapPlaceSet,
    peopleSet: SampleRecapPeopleSet = .mock,
    unavailableReason: RecapUnavailableReason?,
    generation: Int,
    rejectsSaving: Bool,
    faceCheckSeconds: Double = 0
) -> RecapSources {
    let counter = SampleEvaluationCounter()
    return RecapSources(
        library: SampleRecapPhotoLibrary(photoCount: photoCount, placeSet: placeSet),
        store: rejectsSaving ? sampleRecapUnwritableStore() : sampleRecapStore(generation: generation),
        requestPhotoAccess: {},
        loadImage: { try sampleRecapPhotoImage(assetLocalIdentifier: $0, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount), longEdgePixels: $1) },
        // 見本の写真はアプリに同梱した小さい画像のため、縮めた画像も同じ読み方で読む
        loadThumbnail: { try sampleRecapPhotoImage(assetLocalIdentifier: $0, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount), longEdgePixels: $1) },
        analyzePhoto: { assetLocalIdentifier, _ in
            sampleRecapPhotoContentAnalysis(
                assetLocalIdentifier: assetLocalIdentifier,
                monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount),
                photoKindCount: samplePhotoURLs().count
            )
        },
        generate: { _, _ in
            try await Task.sleep(for: .seconds(sampleRecapEvaluationSeconds))
            return sampleRecapEvaluationContent(order: counter.next())
        },
        generateYearComment: { _, _ in
            try await Task.sleep(for: .seconds(sampleRecapEvaluationSeconds))
            // 上限・通信できない時の本物の PCC と同じく、頼むと失敗させる (保存した評価で開いた時に、ひとこと無しで出ることを見本で確かめるため)
            if let unavailableReason {
                throw SampleRecapUnavailableError(reason: unavailableReason)
            }
            return sampleRecapYearComment
        },
        unavailableReason: { unavailableReason },
        placeName: { sampleRecapPlaceName(coordinate: $0, placeSet: placeSet) },
        // 陸地の形はアプリに同梱したものを使う (読むのは端末の中だけで、通信しないため。見本でも本物と同じ地図を確かめられる)
        loadLandRings: { bundledLandRings() },
        detectFaces: { assetLocalIdentifier in
            try await Task.sleep(for: .seconds(faceCheckSeconds))
            return sampleRecapFaces(assetLocalIdentifier: assetLocalIdentifier, peopleSet: peopleSet)
        },
        // 見本の顔は写真を読まずに返すため、覚える置き場はファイルに保存しない (最初の画面が保存した顔と混ぜないため)
        photoFacesStore: PhotoFacesStore(fileURL: nil),
        loadFaceImage: { sampleRecapFaceImage(face: $0) }
    )
}

/// 開発者メニューの見本の評価を置く、端末の一時ディレクトリの SampleYearEvaluations
nonisolated let sampleRecapStoresDirectory = URL.temporaryDirectory.appending(path: "SampleYearEvaluations", directoryHint: .isDirectory)

/// 開発者メニューの見本の評価の保存先。sampleRecapStoresDirectory の下の generation の番号のディレクトリ。
/// 「見本の評価を消す」のたびに番号を変える (消す前に始めた評価がまだ書き込んでいても、消した後の見本に混ざらないようにするため)
nonisolated func sampleRecapStore(generation: Int) -> YearEvaluationsStore {
    YearEvaluationsStore(directory: sampleRecapStoresDirectory.appending(path: String(generation), directoryHint: .isDirectory))
}

/// 開発者メニューの見本で、評価を書き込めない保存先。sampleRecapStoresDirectory の下の unwritable ディレクトリを作って書き込みの許可を外す
/// (読み出しはできるまま。空き容量が足りない時と同じく、書き込みだけが失敗する)。何度呼んでも同じディレクトリを同じ許可にする
nonisolated func sampleRecapUnwritableStore() -> YearEvaluationsStore {
    let directory = sampleRecapStoresDirectory.appending(path: "unwritable", directoryHint: .isDirectory)
    // 作れない・許可を変えられない時は、書き込める保存先のまま流れを通す (開発者メニューの確認の用意で、失敗しても本物の評価には触れないため)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // 0o555: 持ち主も含めて読み出しと中を見ることだけを許し、書き込みを許さない
    try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))
    return YearEvaluationsStore(directory: directory)
}

/// 「見本の評価を消す」: generation より前の番号も含めて見本の評価をすべて消し、次に使う番号 (generation + 1) を返す。
/// 消した後に前の番号の保存先へ書き込まれても、返した番号の保存先には混ざらない。消すディレクトリが無い時も同じ番号を返す
nonisolated func resetSampleRecapStores(generation: Int) -> Int {
    try? FileManager.default.removeItem(at: sampleRecapStoresDirectory)
    return generation + 1
}

/// 見本の評価の order 番目 (0 から) に返す評価の中身。点数を 50〜99 に散らし (順位が見分けられるようにするため)、賞の名前に番号を付ける
nonisolated func sampleRecapEvaluationContent(order: Int) -> PhotoEvaluationContent {
    PhotoEvaluationContent(
        // 37: 50 と互いに素で、続けて評価した写真の点数が離れる歩幅。50 + 0〜49 で 50〜99 の点数にする
        score: 50 + order * 37 % 50,
        awardTitle: "見本の賞 \(order + 1)",
        comment: samplePhotoEvaluationContent.comment
    )
}

/// 見本の評価を返した回数。評価は別々のタスクから呼ばれるため Mutex で守る
nonisolated final class SampleEvaluationCounter: Sendable {
    /// 返した回数
    private let count = Mutex(0)

    /// 今の回数を返し、1 増やす
    func next() -> Int {
        count.withLock { value in
            defer { value += 1 }
            return value
        }
    }
}

/// 開発者メニューの見本で、PCC を使えない理由を選んだ時に 1 年のひとことの依頼が投げるエラー
nonisolated struct SampleRecapUnavailableError: Error {
    /// 選んだ使えない理由
    let reason: RecapUnavailableReason
}

/// アプリに同梱した見本の写真 (SamplePhotos の sample-photo-*.jpg。出どころとライセンスは assets/CREDITS.md) の URL を、ファイル名の順に返す
nonisolated func samplePhotoURLs() -> [URL] {
    (Bundle.main.urls(forResourcesWithExtension: "jpg", subdirectory: nil) ?? [])
        .filter { $0.lastPathComponent.hasPrefix("sample-photo-") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
}

/// SampleRecapPhotoLibrary の写真 (識別子 assetLocalIdentifier は「sample-<月>-<月の中の番号>」) に割り当てる、見本の写真の番号 (0 から photoKindCount 未満)。
/// monthlyCounts は 1 月から 12 月の順の写真の枚数。識別子の形が違う時と photoKindCount が 0 以下の時は nil。
///
/// 月の写真を候補の数 (RecapTuning.standard の candidateLimitPerMonth) の区間に分け、区間の番号と月の番号から見本の写真を決める。
/// 候補を選ぶ処理 (selectCandidates) は同じ見本の写真を割り当てた写真を似た写真として 1 枚だけ残すため、同じ月の候補 (月ごとのハイライトの 5 枚) はいつも別の写真になる。
/// 月ごとに 7 つずらすのは、見本の評価 (sampleRecapEvaluationContent) の点数の上位 12 枚 (12 選) も 17 枚の写真で別々の写真になる歩幅のため (総当たりで確かめた。テストで確かめている)
nonisolated func samplePhotoIndex(assetLocalIdentifier: String, monthlyCounts: [Int], photoKindCount: Int) -> Int? {
    let parts = assetLocalIdentifier.split(separator: "-")
    guard photoKindCount > 0, parts.count == 3, parts[0] == "sample", let month = Int(parts[1]), let photoIndex = Int(parts[2]), monthlyCounts.indices.contains(month - 1) else {
        return nil
    }
    // 7: 上の説明の、月ごとにずらす歩幅
    return (photoIndex * RecapTuning.standard.candidateLimitPerMonth / max(monthlyCounts[month - 1], 1) + 7 * (month - 1)) % photoKindCount
}

/// 見本の写真ライブラリの写真 assetLocalIdentifier (月ごとの枚数は monthlyCounts) の中身を見た結果として、写真に割り当てる見本の写真 (samplePhotoIndex。photoKindCount 種類) の番号から決めた結果を返す。
/// 画像の特徴の数値は見本の写真の番号の位置だけが 1 の並びで、同じ見本の写真を割り当てた写真どうしの距離は 0 (似た写真)、違う見本の写真どうしは √2 になる。
/// 写りの点は見本の写真ごとに決まった値 (番号が小さいほど高い)、書類のような写真は無い。識別子が見本の形でない時と photoKindCount が 0 以下の時は nil
nonisolated func sampleRecapPhotoContentAnalysis(assetLocalIdentifier: String, monthlyCounts: [Int], photoKindCount: Int) -> PhotoContentAnalysis? {
    samplePhotoIndex(assetLocalIdentifier: assetLocalIdentifier, monthlyCounts: monthlyCounts, photoKindCount: photoKindCount).map { index in
        PhotoContentAnalysis(
            overallScore: 1 - Double(index) / Double(photoKindCount),
            isUtility: false,
            featurePrint: (0..<photoKindCount).map { $0 == index ? 1 : 0 }
        )
    }
}

/// 見本の写真ライブラリの写真 assetLocalIdentifier の画像として、同梱した見本の写真 (samplePhotoIndex で選ぶ) を、長辺が longEdgePixels (1 未満は 1) を超えないよう縮めて返す。
/// monthlyCounts は見本の写真ライブラリの月ごとの枚数。同梱した写真が無い時と識別子が見本の形でない時は PhotoImageLoadingError.assetNotFound、読めない時は PhotoImageLoadingError.undecodable を投げる
nonisolated func sampleRecapPhotoImage(assetLocalIdentifier: String, monthlyCounts: [Int], longEdgePixels: Int) throws -> CGImage {
    let urls = samplePhotoURLs()
    guard let index = samplePhotoIndex(assetLocalIdentifier: assetLocalIdentifier, monthlyCounts: monthlyCounts, photoKindCount: urls.count) else {
        throw PhotoImageLoadingError.assetNotFound
    }
    guard
        let image = CGImageSourceCreateWithURL(urls[index] as CFURL, nil).flatMap({
            CGImageSourceCreateThumbnailAtIndex(
                $0,
                0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: max(longEdgePixels, 1),
                ] as CFDictionary
            )
        })
    else {
        throw PhotoImageLoadingError.undecodable
    }
    return image
}
