import Accelerate
import CoreGraphics
import Foundation

/// 写真の中で見つけた 1 つの顔。端末の中だけで作り、端末の外へ送らず、端末に保存しない
nonisolated struct DetectedFace: Equatable, Sendable {
    /// 顔が写っている写真の、写真ライブラリの識別子
    let assetLocalIdentifier: String
    /// 人を見分けるための顔の数値 (同梱した顔のモデル SFace が返す 128 個の数値)。同じ人の顔ほど向きが近い
    let feature: [Float]
    /// 写真の中の顔の枠。写真の幅と高さをそれぞれ 1 とした割合で、左上が原点
    let boundingBox: CGRect
    /// 顔の枠の長い辺の、顔を見つけた画像 (長辺 facePhotoLongEdgePixels) の上でのピクセル数
    let sidePixels: Double
}

/// 振り返りのページ 4 に出す、一緒に写った 1 人
nonisolated struct RecapPerson: Equatable, Sendable {
    /// その人が写っている写真の枚数 (1 枚に同じ人の顔が 2 つあっても 1 と数える)
    let photoCount: Int
    /// 顔がいちばん大きく写っている写真から切り抜いた顔。読めなかった時は nil (ページは丸を色で塗る)
    let faceImage: CGImage?
}

/// photos のうち calendar で数えて year 年に撮った写真 (スクリーンショットを除く) から、顔を調べる写真の識別子を limit 枚まで返す。写真の中身は読まない。
/// 月に偏らないように、12 か月に 1 枚ずつ順に割り当て (写真の無い月・割り当てきった月は飛ばす)、月の中では撮った順に等しい間隔で選ぶ。
/// 返す順は月の順、月の中は撮った順。limit が 0 以下の時は空
nonisolated func facePhotoAssetLocalIdentifiers(photos: [LibraryPhoto], year: Int, calendar: Calendar, limit: Int) -> [String] {
    let photosByMonth = Dictionary(
        grouping:
            photos
            .filter { !$0.isScreenshot && calendar.component(.year, from: $0.creationDate) == year }
            .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) }
    ) { calendar.component(.month, from: $0.creationDate) }
    let quotas = monthlyQuotas(photoCountsByMonth: photosByMonth.mapValues(\.count), limit: limit)
    return (1...12).flatMap { month in
        let monthPhotos = photosByMonth[month] ?? []
        let quota = quotas[month, default: 0]
        return (0..<quota).map { monthPhotos[$0 * monthPhotos.count / quota].localIdentifier }
    }
}

/// faces のうち顔の枠の長い辺 (sidePixels) が minimumFaceSidePixels 以上の顔を、顔の数値のコサイン類似度が sameFaceSimilarity 以上の顔どうしをつないだ束 (似た顔を順につなぐ束ね方) にし、束を 1 人として返す。
/// 小さい顔を外すのは、小さく写った顔の数値が別の人の顔とも似やすく、別の人を 1 つの束につなぐため (issue #92 の実測)。
///
/// 返す一覧が満たすこと:
/// - 枚数は、束の顔が写っている写真の数 (同じ写真の顔は 1 と数える)
/// - 枚数が minimumPhotoCount に満たない束は返さない
/// - 枚数の多い順。枚数が同じなら、いちばん大きく写った顔の枠が大きい人が先 (それも同じなら写真の識別子の順)
/// - peopleCount 人まで。peopleCount が 0 以下の時と faces が空の時は空
/// - largestFace は束の中で顔の枠 (写真に対する面積の割合) がいちばん大きい顔
nonisolated func groupFaces(
    faces allFaces: [DetectedFace], minimumFaceSidePixels: Double, sameFaceSimilarity: Double, minimumPhotoCount: Int, peopleCount: Int
) -> [(photoCount: Int, largestFace: DetectedFace)] {
    let faces = allFaces.filter { $0.sidePixels >= minimumFaceSidePixels }
    guard peopleCount > 0, !faces.isEmpty else { return [] }
    let normalized = faces.map { face in
        let length = sqrt(face.feature.reduce(0) { $0 + $1 * $1 })
        return length > 0 ? face.feature.map { $0 / length } : face.feature
    }
    var parents = Array(faces.indices)
    /// index の顔がつながっている束の、代表の顔の番号 (たどった道を縮めて次から速く引けるようにする)
    func root(index: Int) -> Int {
        var current = index
        while parents[current] != current {
            parents[current] = parents[parents[current]]
            current = parents[current]
        }
        return current
    }
    // 顔の数値の長さが同じ顔どうしだけを比べる。類似度は行列の積でまとめて求める (今年の写真を全部調べると顔が数万になり、1 組ずつの内積では遅いため)
    for (dimension, members) in Dictionary(grouping: faces.indices, by: { normalized[$0].count }) where dimension > 0 {
        let rows = members.flatMap { normalized[$0] }
        var columns = [Float](repeating: 0, count: rows.count)
        vDSP_mtrans(rows, 1, &columns, 1, vDSP_Length(dimension), vDSP_Length(members.count))
        // 512: 1 回の積で求める顔の行の数。512 × 顔の数の類似度 (顔 50,000 で約 100 MB) に収め、iPhone のメモリを使いすぎない見当
        let blockRowCount = 512
        var similarities = [Float](repeating: 0, count: blockRowCount * members.count)
        for blockStart in stride(from: 0, to: members.count, by: blockRowCount) {
            let blockRows = min(blockRowCount, members.count - blockStart)
            rows.withUnsafeBufferPointer { rowPointer in
                vDSP_mmul(
                    rowPointer.baseAddress! + blockStart * dimension, 1, columns, 1, &similarities, 1, vDSP_Length(blockRows), vDSP_Length(members.count), vDSP_Length(dimension))
            }
            similarities.withUnsafeBufferPointer { similarityPointer in
                for row in 0..<blockRows {
                    for column in (blockStart + row + 1)..<members.count where Double(similarityPointer[row * members.count + column]) >= sameFaceSimilarity {
                        parents[root(index: members[blockStart + row])] = root(index: members[column])
                    }
                }
            }
        }
    }
    return Dictionary(grouping: faces.indices) { root(index: $0) }.values
        .map { indices in
            (
                photoCount: Set(indices.map { faces[$0].assetLocalIdentifier }).count,
                largestFace: indices.map { faces[$0] }.max { faceArea(face: $0) < faceArea(face: $1) }!
            )
        }
        .filter { $0.photoCount >= minimumPhotoCount }
        .sorted {
            ($1.photoCount, faceArea(face: $1.largestFace), $0.largestFace.assetLocalIdentifier) < ($0.photoCount, faceArea(face: $0.largestFace), $1.largestFace.assetLocalIdentifier)
        }
        .prefix(peopleCount)
        .map { $0 }
}

/// face の顔の枠の、写真に対する面積の割合
nonisolated func faceArea(face: DetectedFace) -> Double {
    face.boundingBox.width * face.boundingBox.height
}

/// photos から year 年の顔を調べる写真 (facePhotoAssetLocalIdentifiers。上限は tuning.facePhotoLimit) を選んで detectFaces で顔を見つけ (同時に調べるのは tuning.concurrentScanCount 枚まで。見つけた顔は写真の順に並べる)、
/// groupFaces で人ごとに束ね (外す顔の大きさは tuning.minimumFaceSidePixels、近さは tuning.sameFaceSimilarity、最少の枚数は tuning.minimumPersonPhotoCount、人数は tuning.peopleCount)、
/// 人ごとにいちばん大きく写った顔を loadFaceImage で切り抜いて返す。顔の数値と切り抜きは返り値にだけ置き、端末に保存せず端末の外へ送らない。
/// 途中で取り消された時は、まだ調べ始めていない写真を調べず、そこまでに見つけた顔で束ねる。
/// @concurrent: 顔の検出・束ね・切り抜きは重い同期の処理で、呼んだ側 (振り返りを開く画面、MainActor) で動くと読み込みの表示と操作が止まるため、呼んだ側の外で動かす
@concurrent nonisolated func loadRecapPeople(
    photos: [LibraryPhoto],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    detectFaces: @escaping @Sendable (String) async -> [DetectedFace],
    loadFaceImage: @Sendable (DetectedFace) async -> CGImage?
) async -> [RecapPerson] {
    var people: [RecapPerson] = []
    for group in groupFaces(
        faces: await concurrentlyMapped(
            inputs: facePhotoAssetLocalIdentifiers(photos: photos, year: year, calendar: calendar, limit: tuning.facePhotoLimit),
            concurrentCount: tuning.concurrentScanCount,
            operation: detectFaces
        )
        .flatMap { $0 },
        minimumFaceSidePixels: tuning.minimumFaceSidePixels, sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount,
        peopleCount: tuning.peopleCount)
    {
        people.append(RecapPerson(photoCount: group.photoCount, faceImage: await loadFaceImage(group.largestFace)))
    }
    return people
}
