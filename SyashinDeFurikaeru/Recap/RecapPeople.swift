import Accelerate
import CoreGraphics
import Foundation
import Vision

/// 写真の中で見つけた 1 つの顔。端末の中だけで作り、端末の外へ送らない。
/// 次にアプリを開いた時に調べ直さないよう端末の中にだけ保存する (PhotoFacesStore。端末のバックアップから外し、設定から消せる)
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

/// 端末の中に保存する形。顔の数値は 128 個の数を 1 つずつではなく、まとめて 1 つのバイト列 (Float の 4 バイトを並べたもの) にして書く。
/// 数を 1 つずつ書くと、保存するファイルの中で数の 1 つ 1 つが別の値になり、写真 20,000 枚分の読み書きが遅くなるため
nonisolated extension DetectedFace: Codable {
    /// 保存する時のキー
    private enum CodingKeys: String, CodingKey {
        case assetLocalIdentifier
        case feature
        case boundingBox
        case sidePixels
    }

    /// 保存した形から読む。memberwise initializer を残すため extension に書いている
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let featureData = try container.decode(Data.self, forKey: .feature)
        guard featureData.count.isMultiple(of: MemoryLayout<Float>.size) else {
            throw DecodingError.dataCorruptedError(forKey: .feature, in: container, debugDescription: "顔の数値のバイト数が Float の大きさの倍数でない")
        }
        self.init(
            assetLocalIdentifier: try container.decode(String.self, forKey: .assetLocalIdentifier),
            feature: featurePrintValues(data: featureData, elementType: .float),
            boundingBox: try container.decode(CGRect.self, forKey: .boundingBox),
            sidePixels: try container.decode(Double.self, forKey: .sidePixels))
    }

    /// 保存する形に書く
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(assetLocalIdentifier, forKey: .assetLocalIdentifier)
        try container.encode(feature.withUnsafeBytes { Data($0) }, forKey: .feature)
        try container.encode(boundingBox, forKey: .boundingBox)
        try container.encode(sidePixels, forKey: .sidePixels)
    }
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

/// items を、先頭からどこで切っても items の全体から均等に拾った並びになる順に並べ替えて返す (並べ替えた結果は items と同じ要素を 1 つずつ持つ)。
/// 番号を 2 進数で上下の桁を逆にした順 (0 → 1/2 → 1/4 → 3/4 → 1/8 …) で拾う。items を撮った順に渡すと、先頭の何枚かは 1 年に均等に散らばり、続くほど間を埋めていく
nonisolated func evenlySpreadOrder<Item>(items: [Item]) -> [Item] {
    guard items.count > 1 else { return items }
    let bitCount = Int.bitWidth - (items.count - 1).leadingZeroBitCount
    return (0..<(1 << bitCount)).compactMap { number in
        let reversed = (0..<bitCount).reduce(0) { result, bit in result | ((number >> bit) & 1) << (bitCount - 1 - bit) }
        return reversed < items.count ? items[reversed] : nil
    }
}

/// 顔を調べる処理 (loadRecapPeople) の進み具合
nonisolated struct RecapPeopleProgress: Equatable, Sendable {
    /// 顔を調べる写真の枚数
    let totalPhotoCount: Int
    /// 調べ終えた写真の枚数
    let scannedPhotoCount: Int
    /// 調べ始めてからの秒数
    let elapsedSeconds: Double
    /// 調べ終えた写真のうち、調べ損ねた (detectFaces が投げた) 写真の枚数。顔が無い写真と見分けて、人が出ない理由を開発者メニューで確かめるため
    let failedPhotoCount: Int
}

/// 途中の結果で人を束ね直す最初の枚数。16: 束ねる計算は顔が数十では 1 ミリ秒に満たず (issue #92 の束ねる計算の時間の表)、最初の人をなるべく早く出すため小さくする。以後は調べた枚数が倍になるたびに束ね直す
nonisolated let recapPeopleFirstRegroupPhotoCount = 16

/// 途中の結果で人を束ね直す時間の間隔の下限 (秒)。1: 人のページを見ている間に、人が増えるのが分かる見当
nonisolated let recapPeopleRegroupMinimumIntervalSeconds = 1.0

/// 束ね直しの間隔を、直前の束ね直しにかかった時間の何倍以上空けるか。
/// 20: 束ね直しに使う時間を、顔を調べる時間の 5% ほどに抑える見当 (顔が数万になると 1 回の束ね直しが数秒かかるため。issue #92 の束ねる計算の時間の表)
nonisolated let recapPeopleRegroupIntervalMultiplier = 20

/// photos から year 年の顔を調べる写真 (facePhotoAssetLocalIdentifiers。上限は tuning.facePhotoLimit) を選び、1 年に均等に散らばる順 (撮った順を evenlySpreadOrder で並べ替えた順) に detectFaces で顔を見つける
/// (同時に調べるのは tuning.concurrentScanCount 枚まで。detectFaces には写真の識別子と、顔があるかを先に見る画像の長辺 tuning.faceGateLongEdgePixels を渡す)。
/// 顔は groupFaces で人ごとに束ね (外す顔の大きさは tuning.minimumFaceSidePixels、近さは tuning.sameFaceSimilarity、最少の枚数は tuning.minimumPersonPhotoCount、人数は tuning.peopleCount)、
/// 人ごとにいちばん大きく写った顔を loadFaceImage で切り抜く。
///
/// 全部を調べ終える前にも、調べた枚数が recapPeopleFirstRegroupPhotoCount から倍になるたびと、前の束ね直しから recapPeopleRegroupMinimumIntervalSeconds 秒
/// (直前の束ね直しにかかった時間の recapPeopleRegroupIntervalMultiplier 倍の方が長ければその時間) たつたびに、そこまでに見つけた顔で束ねた人を onPeople に渡す。
/// 最後に全部の顔で束ねた人を onPeople に渡して返す。1 枚を調べ終えるたびに、進み具合を onProgress に渡す。
/// 束ねる時の顔の並びは、調べた順によらず撮った順にする (全部を調べ終えた時の結果を、撮った順に調べていた時と同じにするため。束ね方の同点の扱いが顔の並びで決まる)。
/// 切り抜きは同じ顔の分を使い回す。顔の数値と切り抜きは返り値と onPeople にだけ渡し、端末の外へ送らない (顔の数値を端末に保存するのは detectFaces の受け持ち)。
/// detectFaces が投げた写真は、顔が無かった写真と同じく顔を足さずに調べ終えたと数え、その枚数を進み具合の failedPhotoCount に入れる。
/// 途中で取り消された時は、まだ調べ始めていない写真を調べず、そこまでに見つけた顔で束ねる。
/// @concurrent: 顔の検出・束ね・切り抜きは重い同期の処理で、呼んだ側 (MainActor) で動くと画面の操作が止まるため、呼んだ側の外で動かす
@concurrent nonisolated func loadRecapPeople(
    photos: [LibraryPhoto],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    detectFaces: @escaping @Sendable (String, Int) async throws -> [DetectedFace],
    loadFaceImage: @Sendable (DetectedFace) async -> CGImage?,
    onProgress: @Sendable (RecapPeopleProgress) async -> Void = { _ in },
    onPeople: @Sendable ([RecapPerson]) async -> Void = { _ in }
) async -> [RecapPerson] {
    let identifiers = facePhotoAssetLocalIdentifiers(photos: photos, year: year, calendar: calendar, limit: tuning.facePhotoLimit)
    let clock = ContinuousClock()
    let startInstant = clock.now
    var facesByIndex: [Int: [DetectedFace]] = [:]
    var failedPhotoCount = 0
    var faceImages: [FaceImageKey: CGImage?] = [:]
    /// そこまでに見つけた顔を撮った順に並べて束ね、人ごとの切り抜きを付けて返す
    func groupedPeople() async -> [RecapPerson] {
        var people: [RecapPerson] = []
        for group in groupFaces(
            faces: facesByIndex.keys.sorted().flatMap { facesByIndex[$0]! },
            minimumFaceSidePixels: tuning.minimumFaceSidePixels, sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount,
            peopleCount: tuning.peopleCount)
        {
            let key = FaceImageKey(face: group.largestFace)
            if faceImages[key] == nil {
                faceImages[key] = .some(await loadFaceImage(group.largestFace))
            }
            people.append(RecapPerson(photoCount: group.photoCount, faceImage: faceImages[key]!))
        }
        return people
    }
    // nil: 調べ損ねた写真
    await withTaskGroup(of: (Int, [DetectedFace]?).self) { group in
        var order = evenlySpreadOrder(items: Array(identifiers.indices)).makeIterator()
        var startedCount = 0
        while startedCount < max(tuning.concurrentScanCount, 1), !Task.isCancelled, let index = order.next() {
            group.addTask { (index, try? await detectFaces(identifiers[index], tuning.faceGateLongEdgePixels)) }
            startedCount += 1
        }
        var nextRegroupCount = recapPeopleFirstRegroupPhotoCount
        var lastRegroupInstant = startInstant
        var lastRegroupDuration = Duration.zero
        while let (index, faces) = await group.next() {
            // []: 調べ損ねた写真からは顔を足さない
            facesByIndex[index] = faces ?? []
            failedPhotoCount += faces == nil ? 1 : 0
            if !Task.isCancelled, let next = order.next() {
                group.addTask { (next, try? await detectFaces(identifiers[next], tuning.faceGateLongEdgePixels)) }
            }
            await onProgress(
                RecapPeopleProgress(
                    totalPhotoCount: identifiers.count, scannedPhotoCount: facesByIndex.count, elapsedSeconds: (clock.now - startInstant) / .seconds(1),
                    failedPhotoCount: failedPhotoCount))
            guard facesByIndex.count < identifiers.count, !Task.isCancelled,
                facesByIndex.count >= nextRegroupCount
                    || clock.now - lastRegroupInstant >= max(.seconds(recapPeopleRegroupMinimumIntervalSeconds), lastRegroupDuration * recapPeopleRegroupIntervalMultiplier)
            else { continue }
            let regroupStart = clock.now
            await onPeople(await groupedPeople())
            lastRegroupInstant = clock.now
            lastRegroupDuration = lastRegroupInstant - regroupStart
            while nextRegroupCount <= facesByIndex.count {
                nextRegroupCount *= 2
            }
        }
    }
    let people = await groupedPeople()
    await onPeople(people)
    return people
}

/// 切り抜きを使い回すために顔を見分ける値 (同じ写真の同じ枠の顔は同じ切り抜きになる)
nonisolated private struct FaceImageKey: Hashable {
    /// 顔が写っている写真の識別子
    let assetLocalIdentifier: String
    /// 顔の枠の左
    let x: Double
    /// 顔の枠の上
    let y: Double
    /// 顔の枠の幅
    let width: Double
    /// 顔の枠の高さ
    let height: Double

    /// face の写真と枠から作る (呼ぶ側で枠の 4 つの値を並べ直さないため、memberwise とは別に置く)
    init(face: DetectedFace) {
        assetLocalIdentifier = face.assetLocalIdentifier
        x = face.boundingBox.minX
        y = face.boundingBox.minY
        width = face.boundingBox.width
        height = face.boundingBox.height
    }
}
