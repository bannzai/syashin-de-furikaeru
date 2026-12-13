import Accelerate
import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Vision

// 一緒に写った人のページの顔の束ね方を、人ごとの正解が分かる写真の組で測るコマンド。
// アプリの FaceRecognition.swift・RecapPeople.swift などと一緒にビルドし (run.sh)、アプリと同じ顔の検出・顔の数値・写真の選び方を使う。
// 写真と顔の数値はこのプロセスの中だけで扱い、書き出すのは測った数字だけ (写真・顔の数値を書かない)。
// 例外として、混ざった束の顔が正解の誤りかを Commons のページで確かめるため、標準出力にだけ Commons のファイル名と人の名前 (どちらも dataset.json にある公開の情報) を出す。
//
// 使い方: face-measurement <写真のディレクトリ> <dataset.json> <SFace.mlmodelc> <結果のディレクトリ> [--max-photos-per-person <n>]

/// 測る写真の組 (build-dataset.py が書く dataset.json) の形
nonisolated struct MeasurementDataset: Decodable {
    /// 人ごとの写真。写真のファイル名の <人の番号> はこの並びの番号
    let people: [MeasurementPerson]
}

/// 測る写真の組の 1 人
nonisolated struct MeasurementPerson: Decodable {
    /// Commons のその人のカテゴリの名前
    let name: String
    /// その人として取った写真 (Commons のその人のカテゴリにあった写真)
    let files: [MeasurementFile]
}

/// 測る写真の組の写真 1 枚 (書き出さない。数を数えるためだけに読む)
nonisolated struct MeasurementFile: Decodable {
    /// Commons のファイルの名前
    let title: String
}

/// 写真 1 枚を測った結果
nonisolated struct MeasuredPhoto {
    /// 写真の識別子 (ファイル名)。アプリの写真ライブラリの識別子の代わり
    let identifier: String
    /// どの人のカテゴリの写真か (dataset.json の people の番号)
    let personIndex: Int
    /// 写真を読んで長辺 1024 に縮めた秒数
    let loadSeconds: Double
    /// Vision で顔を見つけた秒数
    let detectSeconds: Double
    /// 見つけた顔の数値を SFace で出した秒数 (顔の数の分の合計)
    let featureSeconds: Double
    /// 写真の長い辺 (ピクセル)
    let longEdgePixels: Double
    /// 顔の枠だけを探す検出 (長辺 1024) が見つけた顔の数
    let rectangles1024: Int
    /// 顔があるかを先に見る画像の大きさごとの、先に見た結果
    let gates: [MeasuredGate]
}

/// 写真 1 枚を、顔があるかを先に見る小さい画像 (アプリの libraryPhotoFaces の faceGateLongEdgePixels) で見た結果
nonisolated struct MeasuredGate {
    /// 小さい画像の長辺 (ピクセル)
    let longEdgePixels: Int
    /// 小さい画像に顔の枠が 1 つ以上見つかったか (アプリはこれが false の写真を長辺 1024 で読まない)
    let hasFace: Bool
    /// 小さい画像を読んだ秒数
    let loadSeconds: Double
    /// 小さい画像で顔の枠を探した秒数
    let detectSeconds: Double
}

/// 見つけた顔 1 つ
nonisolated struct MeasuredFace {
    /// アプリの顔の検出が返した顔
    let face: DetectedFace
    /// 顔が写っている写真の番号 (photos の番号)
    let photoIndex: Int
    /// 正解の人 (dataset.json の people の番号)。顔が 1 つだけの写真の顔で、同じ人の顔と似ていると確かめられたものだけに付く。それ以外は nil
    var identity: Int?
    /// 長さを 1 にした顔の数値
    let unit: [Float]
}

/// 1 つの束ね方を測った結果
nonisolated struct ClusteringMetrics: Encodable {
    /// 束ね方の名前と値
    let method: String
    /// 測った人の組。all は全員、A は番号が偶数の人、B は奇数の人 (A で値を選び B で確かめるため)
    let split: String
    /// 人として数える最少の写真の枚数
    let minimumPhotoCount: Int
    /// 出るべき人 (正解の付いた写真が minimumPhotoCount 枚以上の人) の数
    let expectedPeople: Int
    /// 出るべき人のうち、束の多数を占める人として出た人の数
    let foundPeople: Int
    /// foundPeople / expectedPeople
    let foundRatio: Double
    /// 1 人が 2 つ以上の束に割れた時の、余分な束の数の合計
    let splitExtraClusters: Int
    /// 正解の人が 2 人以上入った束の数
    let mixedClusters: Int
    /// 束の中の、多数を占める人と違う正解の付いた顔の数の合計
    let mixedFaces: Int
    /// 枚数が minimumPhotoCount 以上の束の数
    let shownClusters: Int
    /// 正解の付いた顔が 1 つも無い束の数 (複数人の写真に写った人など、正解の分からない人の束)
    let unlabeledClusters: Int
    /// ページに出る束 (枚数の多い peopleCount 個) のうち、よく写る人 (写真 30 枚以上の人) が多数を占める束の数
    let pageFrequentFound: Int
    /// よく写る人の数
    let pageFrequentTotal: Int
    /// ページに出る束のうち、正解の人が 2 人以上入った束の数
    let pageMixedClusters: Int
    /// 枚数が minimumPhotoCount 以上の束のうち、同じ写真の顔が 2 つ以上入った束の数 (1 枚の写真に同じ人は 1 人だけのため、正解の無い顔も含めた混ざりの印)
    let samePhotoClusters: Int
}

/// 測る写真の一部だけで束ねた結果 (顔の数が増えると混ざりやすくなるかを見る。乱数の種を変えて繰り返した平均)
nonisolated struct ScalingMetrics: Encodable {
    /// 使った写真の割合
    let fraction: Double
    /// 束ねる近さ
    let threshold: Double
    /// 束ねる前に外す顔の大きさ (顔の枠の長い辺のピクセル数がこれより小さい顔を外す)
    let minimumFaceSide: Double
    /// 束ねた顔の数の平均
    let faceCount: Double
    /// 出るべき人のうち出た人の割合の平均
    let foundRatio: Double
    /// 正解の人が 2 人以上入った束の数の平均
    let mixedClusters: Double
    /// 同じ写真の顔が 2 つ以上入った束の数の平均
    let samePhotoClusters: Double
}

/// 正解の付いた顔どうしの類似度の分布
nonisolated struct SimilarityMetrics: Encodable {
    /// 数える前に外す顔の大きさ
    let minimumFaceSide: Double
    /// 別の人の組の数
    let differentPairs: Int
    /// 別の人の組の類似度の最大
    let maximumDifferentSimilarity: Double
    /// 近さごとの、別の人の組でその近さ以上の組の数
    let differentPairsAbove: [String: Int]
    /// 同じ人の組の数
    let samePairs: Int
    /// 近さごとの、同じ人の組でその近さ以上の組の割合
    let samePairRatioAbove: [String: Double]
}

/// 顔の見落としの測り方ごとの、見つけた顔の数
nonisolated struct DetectionMetrics: Encodable {
    /// アプリの顔の検出 (長辺 1024・顔の 5 点が取れた顔だけ) が見つけた顔の数
    let appFaces: Int
    /// 顔の枠だけを探す検出 (長辺 1024) が見つけた顔の数
    let rectangles1024Faces: Int
    /// アプリの顔の検出で顔が 0 の写真の数
    let photosWithoutAppFaces: Int
    /// そのうち、長辺 1024 の顔の枠の検出では顔が見つかった写真の数
    let photosWithoutAppFacesButRectangles1024: Int
    /// アプリの顔の検出の顔のうち、枠の長い辺が 64 ピクセル未満の顔の数
    let appFacesSmallerThan64: Int
}

/// 写真ライブラリの大きさと顔を調べる上限ごとに、ページに出る人を測った結果 (乱数の種を変えて繰り返した平均)
nonisolated struct LibraryMetrics: Encodable {
    /// 束ね方の名前と値
    let method: String
    /// 写真ライブラリの今年の写真の枚数 (測る写真の組の写真と、顔の無い写真を足した数)
    let libraryPhotoCount: Int
    /// 顔を調べる写真の上限 (facePhotoLimit)
    let facePhotoLimit: Int
    /// 調べた写真のうち、測る写真の組の写真の枚数の平均
    let scannedDatasetPhotos: Double
    /// 出るべき人 (写真の組の全部を調べた時に正解の付いた写真が 3 枚以上ある人) のうち出た人の割合の平均
    let foundRatio: Double
    /// ページに出る束に、よく写る人が多数を占めて出た数の平均
    let pageFrequentFound: Double
    /// 正解の人が 2 人以上入った束の数の平均
    let mixedClusters: Double
}

/// 顔があるかを先に見る画像の大きさごとに、先に見ることで束ねる結果が変わらないかを測った結果
nonisolated struct GateMetrics: Encodable {
    /// 先に見る画像の長辺 (ピクセル)
    let longEdgePixels: Int
    /// 先に見て顔が無いとした写真の数 (アプリは長辺 1024 で読まない)
    let skippedPhotos: Int
    /// そのうち、長辺 1024 で調べると束ねる大きさ (RecapTuning.standard の minimumFaceSidePixels 以上) の顔がある写真の数
    let skippedPhotosWithGroupedFaces: Int
    /// 先に見て顔が無いとした写真にあった、束ねる大きさの顔の数
    let skippedGroupedFaces: Int
    /// 先に見て顔が無いとした写真の顔を除いて groupFaces で束ねた人が、除かずに束ねた人 (枚数といちばん大きい顔の写真) と同じだったか
    let groupingMatches: Bool
    /// 先に見て顔が無いとした写真の顔を除いて束ねた時の、出るべき人のうち出た人の割合
    let foundRatio: Double
    /// 同じく、正解の人が 2 人以上入った束の数
    let mixedClusters: Int
    /// 1 枚あたりの、小さい画像を読む秒数の中央値
    let medianLoadSeconds: Double
    /// 1 枚あたりの、小さい画像で顔の枠を探す秒数の中央値
    let medianDetectSeconds: Double
}

/// 写真ライブラリの顔を調べる写真を、決まった順に先頭から一部だけ調べた時に、人のページに出る人を測った結果 (乱数の種を変えて繰り返した平均)
nonisolated struct ScanOrderMetrics: Encodable {
    /// 調べる順。evenly はアプリの順 (撮った順を evenlySpreadOrder で並べ替えた順)、taken は撮った順 (facePhotoAssetLocalIdentifiers が返す順)
    let order: String
    /// 写真ライブラリの今年の写真の枚数
    let libraryPhotoCount: Int
    /// 調べた写真の割合 (顔を調べる写真のうち)
    let scannedFraction: Double
    /// 調べた写真の枚数
    let scannedPhotos: Int
    /// 調べた写真のうち、測る写真の組の写真の枚数の平均
    let scannedDatasetPhotos: Double
    /// 出るべき人 (写真の組の全部を調べた時に正解の付いた写真が 3 枚以上ある人) のうち出た人の割合の平均
    let foundRatio: Double
    /// 人のページに出る人の数の平均
    let shownPeople: Double
    /// 正解の人が 2 人以上入った束の数の平均
    let mixedClusters: Double
}

/// アプリの loadRecapPeople を、見本の写真ライブラリと測った顔で動かした結果
nonisolated struct LoadRecapPeopleMetrics: Encodable {
    /// 写真ライブラリの今年の写真の枚数
    let libraryPhotoCount: Int
    /// 乱数の種
    let seed: Int
    /// 途中の結果 (onPeople) を受け取った回数 (最後の結果を含む)
    let peopleUpdates: Int
    /// 人が 1 人以上いる途中の結果を最初に受け取った時に、調べ終えていた写真の枚数 (人が出なかった時は nil)
    let firstPersonScannedPhotos: Int?
    /// 最後の結果が、全部の顔を撮った順に並べて groupFaces で束ねた人 (枚数) と同じだったか
    let finalMatchesGroupFaces: Bool
    /// 最後の結果の人の枚数
    let finalPhotoCounts: [Int]
}

/// 写真ごとの顔を調べた結果を保存する置き場 (PhotoFacesStore) を、写真ライブラリの大きさで読み書きした結果
nonisolated struct PhotoFacesStoreMetrics: Encodable {
    /// 写真ごとの顔の付け方。measured は写真の組の写真に測った顔を付け、ほかの写真は顔なし。twoFacesEveryPhoto は全部の写真に顔を 2 つずつ付ける (顔の多い写真ライブラリの見当)
    let faces: String
    /// 保存した写真の枚数
    let photoCount: Int
    /// 保存した顔の数
    let faceCount: Int
    /// 全部の写真の結果を 1 回で保存した秒数
    let saveSeconds: Double
    /// 保存したファイルを、次にアプリを開いた時と同じく新しい置き場で読んで整えた秒数
    let prepareSeconds: Double
    /// 保存したファイルのバイト数
    let fileBytes: Int
}

/// 束ねる計算の時間を、顔の数を変えて測った結果
nonisolated struct ScaleMetrics: Encodable {
    /// 束ね方の名前
    let method: String
    /// 束ねた顔の数
    let faceCount: Int
    /// かかった秒数
    let seconds: Double
}

/// 書き出す結果の全体
nonisolated struct MeasurementSummary: Encodable {
    /// 測った写真の枚数
    let photoCount: Int
    /// 顔が 1 つ以上見つかった写真の枚数
    let photosWithFaces: Int
    /// 顔が 1 つだけ見つかった写真の枚数
    let singleFacePhotos: Int
    /// 見つけた顔の数
    let faceCount: Int
    /// 正解の付いた顔の数
    let labeledFaceCount: Int
    /// 顔が 1 つだけの写真の顔のうち、同じ人の顔と似ていないため正解を付けなかった顔の数 (カテゴリに別の人の写真が入っているなど)
    let droppedLabelCount: Int
    /// 1 枚あたりの、写真を読む秒数の中央値
    let medianLoadSeconds: Double
    /// 1 枚あたりの、顔を見つける秒数の中央値
    let medianDetectSeconds: Double
    /// 1 枚あたりの、顔の数値を出す秒数の中央値
    let medianFeatureSeconds: Double
    /// アプリの groupFaces とこのコマンドの束ね方で、出る人の枚数が同じだったか (変える前の値 0.40・顔の大きさで外さない時と、RecapTuning.standard の時の両方)
    let appGroupFacesMatches: Bool
    /// 束ね方ごとの結果
    let clustering: [ClusteringMetrics]
    /// 写真ライブラリの大きさと顔を調べる上限ごとの結果
    let library: [LibraryMetrics]
    /// 束ねる計算の時間
    let scale: [ScaleMetrics]
    /// 写真の一部だけで束ねた結果
    let scaling: [ScalingMetrics]
    /// 正解の付いた顔どうしの類似度の分布
    let similarity: [SimilarityMetrics]
    /// 顔の見落とし
    let detection: DetectionMetrics
    /// 顔があるかを先に見る画像の大きさごとの結果
    let gate: [GateMetrics]
    /// 調べる順と調べた割合ごとの結果
    let scanOrder: [ScanOrderMetrics]
    /// アプリの loadRecapPeople を動かした結果
    let loadRecapPeople: [LoadRecapPeopleMetrics]
    /// 顔を調べた結果を保存する置き場の読み書き
    let photoFacesStore: [PhotoFacesStoreMetrics]
}

/// 乱数の種から同じ並びを返す乱数 (SplitMix64)。測るたびに同じ結果にするため
nonisolated struct SeededGenerator: RandomNumberGenerator {
    /// 次に返す値のもと
    var state: UInt64

    /// 次の乱数
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// url の写真を、向きを反映して長辺 longEdgePixels 以下に縮めて読む。読めない時は nil
nonisolated func loadImage(url: URL, longEdgePixels: Int) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdgePixels,
        ] as CFDictionary)
}

/// operation にかかった秒数と、operation の結果
nonisolated func timed<Value>(operation: () async -> Value) async -> (Value, Double) {
    let start = ContinuousClock.now
    // タプルの要素は左から評価されるため、operation を終えてから時間を測る
    return (await operation(), (ContinuousClock.now - start) / .seconds(1))
}

/// image の中の顔の数を、顔の枠だけを探す Vision の検出で数える (アプリの検出が顔を見落としているかを比べるため)。検出できない時は 0
nonisolated func faceRectangleCount(image: CGImage) -> Int {
    let request = VNDetectFaceRectanglesRequest()
    guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return 0 }
    return request.results?.count ?? 0
}

/// values の中央値。空の時は 0
nonisolated func median(values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    return values.sorted()[values.count / 2]
}

/// feature を長さ 1 にした数値
nonisolated func unitVector(feature: [Float]) -> [Float] {
    let length = sqrt(feature.reduce(0) { $0 + $1 * $1 })
    return length > 0 ? feature.map { $0 / length } : feature
}

/// faces の全部の組のコサイン類似度 (faces.count × faces.count。行ごとに並ぶ)
nonisolated func similarityMatrix(faces: [MeasuredFace]) -> [Float] {
    let count = faces.count
    let dimension = faces.first?.unit.count ?? 0
    let rows = faces.flatMap(\.unit)
    var columns = [Float](repeating: 0, count: rows.count)
    vDSP_mtrans(rows, 1, &columns, 1, vDSP_Length(dimension), vDSP_Length(count))
    var result = [Float](repeating: 0, count: count * count)
    vDSP_mmul(rows, 1, columns, 1, &result, 1, vDSP_Length(count), vDSP_Length(count), vDSP_Length(dimension))
    return result
}

/// union-find の代表の番号 (たどった道を縮める)
nonisolated func root(parents: inout [Int], index: Int) -> Int {
    var current = index
    while parents[current] != current {
        parents[current] = parents[parents[current]]
        current = parents[current]
    }
    return current
}

/// members (顔の番号) を、類似度が threshold 以上の顔どうしをつないだ束にする (今のアプリの groupFaces と同じ束ね方)
nonisolated func singleLinkage(members: [Int], threshold: Float, similarities: [Float], faceCount: Int) -> [[Int]] {
    var parents = Array(members.indices)
    for first in members.indices {
        for second in members.indices where second > first && similarities[members[first] * faceCount + members[second]] >= threshold {
            parents[root(parents: &parents, index: first)] = root(parents: &parents, index: second)
        }
    }
    return Dictionary(grouping: members.indices) { root(parents: &parents, index: $0) }.values.map { $0.map { members[$0] } }
}

/// members を、束どうしの全部の顔の組の類似度の平均が threshold 以上の間、平均の最も高い 2 つの束をつなぐことを繰り返した束にする (平均でつなぐ束ね方。比べるためだけに測る)
nonisolated func averageLinkage(members: [Int], threshold: Float, similarities: [Float], faceCount: Int) -> [[Int]] {
    let count = members.count
    var matrix = [Float](repeating: 0, count: count * count)
    for first in 0..<count {
        for second in 0..<count {
            matrix[first * count + second] = first == second ? -.infinity : similarities[members[first] * faceCount + members[second]]
        }
    }
    var sizes = [Int](repeating: 1, count: count)
    var active = [Bool](repeating: true, count: count)
    var clusters = members.map { [$0] }
    while true {
        var best: Float = -.infinity
        var pair = (0, 0)
        for first in 0..<count where active[first] {
            for second in (first + 1)..<max(count, first + 1) where active[second] && matrix[first * count + second] > best {
                best = matrix[first * count + second]
                pair = (first, second)
            }
        }
        guard best >= threshold else { break }
        let (keep, remove) = pair
        for other in 0..<count where active[other] && other != keep && other != remove {
            let value = (Float(sizes[keep]) * matrix[keep * count + other] + Float(sizes[remove]) * matrix[remove * count + other]) / Float(sizes[keep] + sizes[remove])
            matrix[keep * count + other] = value
            matrix[other * count + keep] = value
        }
        sizes[keep] += sizes[remove]
        active[remove] = false
        clusters[keep] += clusters[remove]
    }
    return (0..<count).filter { active[$0] }.map { clusters[$0] }
}

/// clusters を、出るべき人・出た人・割れた束・混ざった束で測る。ページに出る束は、枚数の多い順 (同じなら顔の大きい順) に peopleCount 個
nonisolated func evaluate(
    method: String,
    split: String,
    clusters: [[Int]],
    faces: [MeasuredFace],
    expectedIdentities: Set<Int>,
    frequentIdentities: Set<Int>,
    minimumPhotoCount: Int,
    peopleCount: Int
) -> ClusteringMetrics {
    let shown: [(members: [Int], photoCount: Int, largestArea: Double)] = clusters.map { (members: [Int]) -> (members: [Int], photoCount: Int, largestArea: Double) in
        (
            members: members,
            photoCount: Set(members.map { (index: Int) -> Int in faces[index].photoIndex }).count,
            largestArea: members.map { (index: Int) -> Double in faceArea(face: faces[index].face) }.max() ?? 0
        )
    }
    .filter { $0.photoCount >= minimumPhotoCount }
    .sorted { ($1.photoCount, $1.largestArea) < ($0.photoCount, $0.largestArea) }
    let majorities: [(identity: Int?, mixed: Bool, minorityFaces: Int)] = shown.map { cluster -> (identity: Int?, mixed: Bool, minorityFaces: Int) in
        let counts: [Int: Int] = Dictionary(grouping: cluster.members.compactMap { (index: Int) -> Int? in faces[index].identity }) { $0 }.mapValues(\.count)
        guard let top = counts.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) }) else { return (nil, false, 0) }
        return (top.key, counts.count > 1, counts.values.reduce(0, +) - top.value)
    }
    let clustersByIdentity = Dictionary(grouping: majorities.compactMap(\.identity)) { $0 }.mapValues(\.count)
    let found = Set(clustersByIdentity.keys).intersection(expectedIdentities)
    let page = majorities.prefix(peopleCount)
    return ClusteringMetrics(
        method: method,
        split: split,
        minimumPhotoCount: minimumPhotoCount,
        expectedPeople: expectedIdentities.count,
        foundPeople: found.count,
        foundRatio: expectedIdentities.isEmpty ? 0 : Double(found.count) / Double(expectedIdentities.count),
        splitExtraClusters: clustersByIdentity.values.map { $0 - 1 }.reduce(0, +),
        mixedClusters: majorities.filter(\.mixed).count,
        mixedFaces: majorities.map(\.minorityFaces).reduce(0, +),
        shownClusters: shown.count,
        unlabeledClusters: majorities.filter { $0.identity == nil }.count,
        pageFrequentFound: Set(page.compactMap(\.identity)).intersection(frequentIdentities).count,
        pageFrequentTotal: frequentIdentities.count,
        pageMixedClusters: page.filter(\.mixed).count,
        samePhotoClusters: shown.filter { $0.members.count > $0.photoCount }.count
    )
}

/// identities の人のうち、正解の付いた顔の写真が minimumPhotoCount 枚以上ある人 (members の顔だけで数える)
nonisolated func identitiesWithPhotos(members: [Int], faces: [MeasuredFace], minimumPhotoCount: Int) -> Set<Int> {
    Set(
        Dictionary(grouping: members.compactMap { index in faces[index].identity.map { ($0, faces[index].photoIndex) } }) { $0.0 }
            .filter { Set($0.value.map(\.1)).count >= minimumPhotoCount }.keys)
}

/// 測り方の 1 つ (名前と、顔の番号から束を作る処理)
nonisolated struct ClusteringMethod {
    /// 結果に書く名前と値
    let name: String
    /// 顔の枠の長い辺がこのピクセル数より小さい顔を束ねる前に外す
    let minimumFaceSide: Double
    /// 顔の番号の一覧から束を作る
    let cluster: ([Int]) -> [[Int]]
}

// MARK: - 本体

/// arguments (コマンドの引数) の写真の組を測り、結果のディレクトリに summary.json と summary.md を書き、summary.md を標準出力にも出す。
/// 引数が足りない時は使い方を出して終了コード 2 で終わる
func measure(arguments: [String]) async throws {

    guard arguments.count >= 5 else {
        FileHandle.standardError.write(Data("使い方: face-measurement <写真のディレクトリ> <dataset.json> <SFace.mlmodelc> <結果のディレクトリ> [--max-photos-per-person <n>]\n".utf8))
        exit(2)
    }
    let imageDirectory = URL(fileURLWithPath: arguments[1])
    let dataset = try JSONDecoder().decode(MeasurementDataset.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
    let model = SFaceModel(modelURL: URL(fileURLWithPath: arguments[3]))
    let resultDirectory = URL(fileURLWithPath: arguments[4])
    // Int.max: 引数が無ければ写真の組の全部を測る
    let maxPhotosPerPerson = arguments.firstIndex(of: "--max-photos-per-person").flatMap { Int(arguments[$0 + 1]) } ?? Int.max
    // 1024: アプリが顔を調べる時に読む写真の長辺 (RecapHomeView.swift の facePhotoLongEdgePixels) と同じ
    let longEdgePixels = 1024
    let tuning = RecapTuning.standard
    // 256〜768: アプリの既定 (RecapTuning.standard の faceGateLongEdgePixels) の前後で、顔の見落としと速さの変わり方を見る大きさ
    let gateLongEdgePixelsList = [256, 384, 512, 768]

    var photos: [MeasuredPhoto] = []
    var faces: [MeasuredFace] = []
    for (personIndex, person) in dataset.people.enumerated() {
        for fileIndex in person.files.indices.prefix(maxPhotosPerPerson) {
            let identifier = String(format: "%03d-%03d.jpg", personIndex, fileIndex)
            let (image, loadSeconds) = await timed { loadImage(url: imageDirectory.appendingPathComponent(identifier), longEdgePixels: longEdgePixels) }
            guard let image, let pixels = rgbaPixels(image: image) else { continue }
            let (visionFaces, detectSeconds) = await timed { (try? await detectVisionFaces(image: image)) ?? [] }
            let (detected, featureSeconds) = await timed {
                (try? await detectedFaces(visionFaces: visionFaces, image: image, pixels: pixels, assetLocalIdentifier: identifier, model: model)) ?? []
            }
            // 小さい画像を読めない時は、アプリ (libraryPhotoFaces) と同じく長辺 1024 で調べる扱いにする。
            // 顔の枠を探し損ねた時は、アプリは何も覚えずに次に頼まれた時に調べ直すため、ここでは見落としに数えず長辺 1024 で調べる扱いにする
            var gates: [MeasuredGate] = []
            for gateLongEdgePixels in gateLongEdgePixelsList {
                let (gateImage, gateLoadSeconds) = await timed { loadImage(url: imageDirectory.appendingPathComponent(identifier), longEdgePixels: gateLongEdgePixels) }
                // true: 読めない・探し損ねた時は、アプリと同じく長辺 1024 で調べる扱いにする (上のコメント)
                let (hasFace, gateDetectSeconds) = await timed {
                    if let gateImage { (try? await imageHasFaceRectangle(image: gateImage)) ?? true } else { true }
                }
                gates.append(MeasuredGate(longEdgePixels: gateLongEdgePixels, hasFace: hasFace, loadSeconds: gateLoadSeconds, detectSeconds: gateDetectSeconds))
            }
            for face in detected {
                faces.append(
                    MeasuredFace(
                        face: face,
                        photoIndex: photos.count,
                        identity: detected.count == 1 ? personIndex : nil,
                        unit: unitVector(feature: face.feature)
                    ))
            }
            photos.append(
                MeasuredPhoto(
                    identifier: identifier, personIndex: personIndex, loadSeconds: loadSeconds, detectSeconds: detectSeconds, featureSeconds: featureSeconds,
                    longEdgePixels: Double(max(image.width, image.height)),
                    rectangles1024: faceRectangleCount(image: image),
                    gates: gates))
        }
    }
    let similarities = similarityMatrix(faces: faces)

    // 正解の確かめ: 顔が 1 つだけの写真の顔のうち、同じ人の正解の顔の 4 分の 1 以上 (少なくとも 1 つ) と 0.30 以上似ている顔だけに正解を残す。
    // Commons の人のカテゴリには、その人が写っていない写真 (会場・共演者だけの写真) も入るため。0.30: 別の人の組の類似度の最大 0.380 (issue #47 の実測) より低く、同じ人の組の大半が超える見当
    let labelSimilarity: Float = 0.30
    var droppedLabelCount = 0
    for (_, members) in Dictionary(grouping: faces.indices.filter({ faces[$0].identity != nil }), by: { faces[$0].identity! }) {
        for member in members
        where members.filter({ $0 != member && similarities[member * faces.count + $0] >= labelSimilarity }).count < max(1, Int((Double(members.count - 1) * 0.25).rounded(.up))) {
            faces[member].identity = nil
            droppedLabelCount += 1
        }
    }
    let datasetCounts = dataset.people.map { min($0.files.count, maxPhotosPerPerson) }
    // 30: build-dataset.py の「よく写る人」(40 枚) と「時々写る人」(15 枚) の間
    let frequentIdentities = Set(datasetCounts.indices.filter { datasetCounts[$0] >= 30 })
    let allFaces = Array(faces.indices)

    // 束ね方の候補。issue #92 で変える前の作り (single 0.40、顔の大きさで外さない) が基準
    var methods: [ClusteringMethod] = []
    for hundredths in stride(from: 40, through: 64, by: 2) {
        let threshold = Float(hundredths) / 100
        for minimumFaceSide in [0.0, 48, 64, 80, 96] {
            methods.append(
                ClusteringMethod(name: String(format: "single t=%.2f side>=%.0f", threshold, minimumFaceSide), minimumFaceSide: minimumFaceSide) {
                    singleLinkage(members: $0, threshold: threshold, similarities: similarities, faceCount: faces.count)
                })
        }
    }
    for threshold in [Float(0.30), 0.35, 0.40, 0.45] {
        for minimumFaceSide in [0.0, 64] {
            methods.append(
                ClusteringMethod(name: String(format: "average t=%.2f side>=%.0f", threshold, minimumFaceSide), minimumFaceSide: minimumFaceSide) {
                    averageLinkage(members: $0, threshold: threshold, similarities: similarities, faceCount: faces.count)
                })
        }
    }

    // 混ざった束の顔を確かめる束ね方 (混ざりが 0 と 1 の境目にあるもの)
    let inspectedMethods: Set<String> = [
        "single t=0.48 side>=48", "single t=0.50 side>=48", "single t=0.52 side>=64", "single t=0.56 side>=64", "average t=0.35 side>=0", "average t=0.40 side>=0",
    ]
    var clusteringMetrics: [ClusteringMetrics] = []
    for method in methods {
        // 人の組: 全員と、人の番号の偶数 (A) と奇数 (B)。A で値を選び、B で確かめる (値を選んだ写真と確かめる写真を分けるため)
        for split: (name: String, members: [Int]) in [
            ("all", allFaces),
            ("A", allFaces.filter { photos[faces[$0].photoIndex].personIndex % 2 == 0 }),
            ("B", allFaces.filter { photos[faces[$0].photoIndex].personIndex % 2 == 1 }),
        ] {
            let clusters = method.cluster(split.members.filter { faces[$0].face.sidePixels >= method.minimumFaceSide })
            for minimumPhotoCount in [2, 3] {
                clusteringMetrics.append(
                    evaluate(
                        method: method.name, split: split.name, clusters: clusters, faces: faces,
                        expectedIdentities: identitiesWithPhotos(members: split.members, faces: faces, minimumPhotoCount: minimumPhotoCount),
                        frequentIdentities: frequentIdentities, minimumPhotoCount: minimumPhotoCount, peopleCount: tuning.peopleCount))
            }
            guard split.name == "all", inspectedMethods.contains(method.name) else { continue }
            for cluster in clusters where Set(cluster.map { faces[$0].photoIndex }).count >= 3 {
                let counts = Dictionary(grouping: cluster.compactMap { faces[$0].identity }) { $0 }.mapValues(\.count)
                guard counts.count > 1, let majority = counts.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) })?.key else { continue }
                print("混ざった束 \(method.name): 顔 \(cluster.count) / 多数 \(dataset.people[majority].name) (\(counts[majority]!))")
                for index in cluster where faces[index].identity != nil && faces[index].identity != majority {
                    let photo = photos[faces[index].photoIndex]
                    print(
                        String(
                            format: "  少数: %@ / %@ / 顔 %.0f px / 多数の顔との類似度の最大 %.3f", dataset.people[faces[index].identity!].name,
                            dataset.people[photo.personIndex].files[Int(photo.identifier.dropFirst(4).prefix(3))!].title, faces[index].face.sidePixels,
                            cluster.filter { faces[$0].identity == majority }.map { similarities[index * faces.count + $0] }.max() ?? 0))
                }
            }
        }
    }

    // このコマンドの束ね方がアプリの groupFaces と同じ結果になることを確かめる (このコマンドの束ね方で測った数字が、アプリの数字であるため)。
    // 0.40・0: 変える前の RecapTuning.standard の近さと顔の大きさ
    let appGroupFacesMatches = [(similarity: 0.40, minimumFaceSidePixels: 0.0), (tuning.sameFaceSimilarity, tuning.minimumFaceSidePixels)].allSatisfy { setting in
        groupFaces(
            faces: faces.map(\.face), minimumFaceSidePixels: setting.minimumFaceSidePixels, sameFaceSimilarity: setting.similarity, minimumPhotoCount: tuning.minimumPersonPhotoCount,
            peopleCount: Int.max
        ).map(\.photoCount)
            == singleLinkage(
                members: allFaces.filter { faces[$0].face.sidePixels >= setting.minimumFaceSidePixels }, threshold: Float(setting.similarity), similarities: similarities,
                faceCount: faces.count
            )
            .map { Set($0.map { faces[$0].photoIndex }).count }.filter { $0 >= tuning.minimumPersonPhotoCount }.sorted(by: >)
    }

    // 写真の一部だけで束ねる: 顔の数が増えると、混ざりが 0 になる近さが上がり続けるかを見る
    var scalingMetrics: [ScalingMetrics] = []
    for fraction in [0.25, 0.5, 0.75, 1.0] {
        // 5: 乱数の種を変えて繰り返す回数。どの写真を選ぶかによる揺れをならす見当 (全部を使う時は 1 回)
        let samples = (0..<(fraction < 1 ? 5 : 1)).map { seed in
            var generator = SeededGenerator(state: UInt64(1_000 + seed))
            return Set(photos.indices.shuffled(using: &generator).prefix(Int(Double(photos.count) * fraction)))
        }
        for hundredths in stride(from: 40, through: 64, by: 2) {
            for minimumFaceSide in [0.0, 64] {
                let results = samples.map { sample in
                    let members = allFaces.filter { sample.contains(faces[$0].photoIndex) && faces[$0].face.sidePixels >= minimumFaceSide }
                    return (
                        members.count,
                        evaluate(
                            method: "", split: "", clusters: singleLinkage(members: members, threshold: Float(hundredths) / 100, similarities: similarities, faceCount: faces.count),
                            faces: faces, expectedIdentities: identitiesWithPhotos(members: allFaces.filter { sample.contains(faces[$0].photoIndex) }, faces: faces, minimumPhotoCount: 3),
                            frequentIdentities: frequentIdentities, minimumPhotoCount: 3, peopleCount: tuning.peopleCount)
                    )
                }
                scalingMetrics.append(
                    ScalingMetrics(
                        fraction: fraction, threshold: Double(hundredths) / 100, minimumFaceSide: minimumFaceSide,
                        faceCount: Double(results.map(\.0).reduce(0, +)) / Double(results.count),
                        foundRatio: results.map(\.1.foundRatio).reduce(0, +) / Double(results.count),
                        mixedClusters: Double(results.map(\.1.mixedClusters).reduce(0, +)) / Double(results.count),
                        samePhotoClusters: Double(results.map(\.1.samePhotoClusters).reduce(0, +)) / Double(results.count)))
            }
        }
    }

    // 正解の付いた顔どうしの類似度の分布
    let reportedThresholds = stride(from: 40, through: 64, by: 4).map { String(format: "%.2f", Double($0) / 100) }
    let similarityMetrics = [0.0, 64].map { minimumFaceSide in
        let labeled = allFaces.filter { faces[$0].identity != nil && faces[$0].face.sidePixels >= minimumFaceSide }
        var different: [Float] = []
        var same: [Float] = []
        for first in labeled.indices {
            for second in labeled.indices where second > first {
                if faces[labeled[first]].identity == faces[labeled[second]].identity {
                    same.append(similarities[labeled[first] * faces.count + labeled[second]])
                } else {
                    different.append(similarities[labeled[first] * faces.count + labeled[second]])
                }
            }
        }
        return SimilarityMetrics(
            minimumFaceSide: minimumFaceSide,
            differentPairs: different.count,
            maximumDifferentSimilarity: Double(different.max() ?? 0),
            differentPairsAbove: Dictionary(uniqueKeysWithValues: reportedThresholds.map { key in (key, different.filter { Double($0) >= Double(key)! }.count) }),
            samePairs: same.count,
            samePairRatioAbove: Dictionary(
                uniqueKeysWithValues: reportedThresholds.map { key in (key, same.isEmpty ? 0 : Double(same.filter { Double($0) >= Double(key)! }.count) / Double(same.count)) })
        )
    }

    // 写真ライブラリの中の写真の組: 写真の組の写真を、顔の無い写真と混ぜて 1 年に散らし、アプリの facePhotoAssetLocalIdentifiers で調べる写真を選ぶ
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    // 2026: 写真の撮影日時を置く年。どの年でも結果は同じ
    let year = 2026
    let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
    let expectedInLibrary = identitiesWithPhotos(members: allFaces, faces: faces, minimumPhotoCount: 3)
    let facesByPhoto = Dictionary(grouping: allFaces) { faces[$0].photoIndex }
    var libraryMetrics: [LibraryMetrics] = []
    for method in methods where ["single t=0.40 side>=0", "single t=0.52 side>=64", "single t=0.56 side>=64", "single t=0.60 side>=64"].contains(method.name) {
        for libraryPhotoCount in [photos.count, 5_000, 20_000] {
            // 300 は今の上限、写真ライブラリの枚数は全部を調べる時
            for limit in Set([300, 1_000, 3_000, 5_000, 10_000].filter { $0 < libraryPhotoCount } + [libraryPhotoCount]).sorted() {
                var results: [(scanned: Int, found: Double, page: Int, mixed: Int)] = []
                // 5: 乱数の種を変えて繰り返す回数。写真の撮影日時の散らし方による揺れをならす見当
                for seed in 0..<5 {
                    var generator = SeededGenerator(state: UInt64(seed))
                    let scanned = facePhotoAssetLocalIdentifiers(
                        photos: (0..<libraryPhotoCount).map { index in
                            LibraryPhoto(
                                localIdentifier: index < photos.count ? String(index) : "filler-\(index)",
                                creationDate: yearStart.addingTimeInterval(Double.random(in: 0..<(365 * 86_400), using: &generator)),
                                isFavorite: false, isScreenshot: false)
                        },
                        year: year, calendar: calendar, limit: limit
                    ).compactMap(Int.init)
                    let members = scanned.flatMap { facesByPhoto[$0] ?? [] }.filter { faces[$0].face.sidePixels >= method.minimumFaceSide }
                    let metrics = evaluate(
                        method: method.name, split: "all", clusters: members.isEmpty ? [] : method.cluster(members), faces: faces, expectedIdentities: expectedInLibrary,
                        frequentIdentities: frequentIdentities, minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: tuning.peopleCount)
                    results.append((scanned.count, metrics.foundRatio, metrics.pageFrequentFound, metrics.mixedClusters))
                }
                libraryMetrics.append(
                    LibraryMetrics(
                        method: method.name, libraryPhotoCount: libraryPhotoCount, facePhotoLimit: limit,
                        scannedDatasetPhotos: Double(results.map(\.scanned).reduce(0, +)) / Double(results.count),
                        foundRatio: results.map(\.found).reduce(0, +) / Double(results.count),
                        pageFrequentFound: Double(results.map(\.page).reduce(0, +)) / Double(results.count),
                        mixedClusters: Double(results.map(\.mixed).reduce(0, +)) / Double(results.count)))
            }
        }
    }

    // 顔があるかを先に見る: 先に見て顔が無いとした写真の顔を除いても、束ねた人が変わらないかを見る
    let ungroupedPeople = groupFaces(
        faces: faces.map(\.face), minimumFaceSidePixels: tuning.minimumFaceSidePixels, sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount,
        peopleCount: Int.max
    ).map { "\($0.photoCount) \($0.largestFace.assetLocalIdentifier)" }
    let gateMetrics = gateLongEdgePixelsList.enumerated().map { gateIndex, gateLongEdgePixels in
        let skipped = Set(photos.indices.filter { !photos[$0].gates[gateIndex].hasFace })
        let skippedGroupedFaces = allFaces.filter { skipped.contains(faces[$0].photoIndex) && faces[$0].face.sidePixels >= tuning.minimumFaceSidePixels }
        let gatedFaces = allFaces.filter { !skipped.contains(faces[$0].photoIndex) }
        let metrics = evaluate(
            method: "", split: "",
            clusters: singleLinkage(
                members: gatedFaces.filter { faces[$0].face.sidePixels >= tuning.minimumFaceSidePixels }, threshold: Float(tuning.sameFaceSimilarity), similarities: similarities,
                faceCount: faces.count),
            faces: faces, expectedIdentities: identitiesWithPhotos(members: allFaces, faces: faces, minimumPhotoCount: tuning.minimumPersonPhotoCount),
            frequentIdentities: frequentIdentities, minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: tuning.peopleCount)
        return GateMetrics(
            longEdgePixels: gateLongEdgePixels,
            skippedPhotos: skipped.count,
            skippedPhotosWithGroupedFaces: Set(skippedGroupedFaces.map { faces[$0].photoIndex }).count,
            skippedGroupedFaces: skippedGroupedFaces.count,
            groupingMatches: groupFaces(
                faces: gatedFaces.map { faces[$0].face }, minimumFaceSidePixels: tuning.minimumFaceSidePixels, sameFaceSimilarity: tuning.sameFaceSimilarity,
                minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: Int.max
            ).map { "\($0.photoCount) \($0.largestFace.assetLocalIdentifier)" } == ungroupedPeople,
            foundRatio: metrics.foundRatio,
            mixedClusters: metrics.mixedClusters,
            medianLoadSeconds: median(values: photos.map { $0.gates[gateIndex].loadSeconds }),
            medianDetectSeconds: median(values: photos.map { $0.gates[gateIndex].detectSeconds }))
    }

    // 調べる順: 20,000 枚の写真ライブラリで、アプリの順 (1 年に均等に散らばる順) と撮った順に、先頭から一部だけ調べた時に出る人を比べる
    // 20,000: owner の今年の写真の枚数 (issue #75)
    let scanOrderLibraryPhotoCount = 20_000
    // 0.01〜1: 調べ始めてすぐ (数百枚) から全部までを、人が出始める所が見える細かさで刻む
    let scannedFractions = [0.01, 0.02, 0.05, 0.1, 0.2, 0.3, 0.5, 0.75, 1.0]
    var scanOrderResults: [String: [Double: [(scannedDataset: Int, found: Double, shown: Int, mixed: Int)]]] = [:]
    var loadRecapPeopleMetrics: [LoadRecapPeopleMetrics] = []
    var photoFacesStoreMetrics: [PhotoFacesStoreMetrics] = []
    // 5: 乱数の種を変えて繰り返す回数。写真の組の写真を 1 年に散らす置き方による揺れをならす見当 (上の写真ライブラリの計測と同じ)
    for seed in 0..<5 {
        var generator = SeededGenerator(state: UInt64(seed))
        let libraryPhotos = (0..<scanOrderLibraryPhotoCount).map { index in
            LibraryPhoto(
                localIdentifier: index < photos.count ? String(index) : "filler-\(index)",
                creationDate: yearStart.addingTimeInterval(Double.random(in: 0..<(365 * 86_400), using: &generator)),
                isFavorite: false, isScreenshot: false)
        }
        let identifiers = facePhotoAssetLocalIdentifiers(photos: libraryPhotos, year: year, calendar: calendar, limit: tuning.facePhotoLimit)
        for (order, orderedIdentifiers) in [("evenly", evenlySpreadOrder(items: identifiers)), ("taken", identifiers)] {
            for fraction in scannedFractions {
                let scanned = orderedIdentifiers.prefix(Int((Double(orderedIdentifiers.count) * fraction).rounded(.up))).compactMap(Int.init)
                let members = scanned.flatMap { facesByPhoto[$0] ?? [] }.filter { faces[$0].face.sidePixels >= tuning.minimumFaceSidePixels }
                let metrics = evaluate(
                    method: "", split: "",
                    clusters: members.isEmpty ? [] : singleLinkage(members: members, threshold: Float(tuning.sameFaceSimilarity), similarities: similarities, faceCount: faces.count),
                    faces: faces, expectedIdentities: expectedInLibrary, frequentIdentities: frequentIdentities, minimumPhotoCount: tuning.minimumPersonPhotoCount,
                    peopleCount: tuning.peopleCount)
                scanOrderResults[order, default: [:]][fraction, default: []].append((scanned.count, metrics.foundRatio, min(metrics.shownClusters, tuning.peopleCount), metrics.mixedClusters))
            }
        }

        // アプリの loadRecapPeople を、写真ごとの顔を測った顔に差し替えて動かし、途中の結果と最後の結果を見る
        let peopleUpdates = Mutex<[(scanned: Int, peopleCount: Int)]>([])
        let scannedCount = Mutex(0)
        let finalPeople = await loadRecapPeople(
            photos: libraryPhotos, year: year, calendar: calendar, tuning: tuning,
            detectFaces: { [faces] identifier, _ in Int(identifier).map { (facesByPhoto[$0] ?? []).map { faces[$0].face } } ?? [] },
            loadFaceImage: { _ in nil },
            onProgress: { progress in scannedCount.withLock { $0 = progress.scannedPhotoCount } },
            onPeople: { people in
                peopleUpdates.withLock { $0.append((scannedCount.withLock { $0 }, people.count)) }
            })
        loadRecapPeopleMetrics.append(
            LoadRecapPeopleMetrics(
                libraryPhotoCount: scanOrderLibraryPhotoCount, seed: seed,
                peopleUpdates: peopleUpdates.withLock { $0.count },
                firstPersonScannedPhotos: peopleUpdates.withLock { $0.first { $0.peopleCount > 0 }?.scanned },
                finalMatchesGroupFaces: finalPeople.map(\.photoCount)
                    == groupFaces(
                        faces: identifiers.compactMap(Int.init).flatMap { facesByPhoto[$0] ?? [] }.map { faces[$0].face }, minimumFaceSidePixels: tuning.minimumFaceSidePixels,
                        sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: tuning.peopleCount
                    ).map(\.photoCount),
                finalPhotoCounts: finalPeople.map(\.photoCount)))

        // 保存する置き場の読み書き: 1 つ目の種の写真ライブラリで、全部の写真の結果を保存して、新しい置き場で読み直す
        if seed == 0 {
            for facePlacement in ["measured", "twoFacesEveryPhoto"] {
                let storeFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("face-measurement-store-\(facePlacement)/faces.plist")
                let version = currentPhotoFacesVersion(faceGateLongEdgePixels: tuning.faceGateLongEdgePixels)
                let store = PhotoFacesStore(fileURL: storeFileURL)
                await store.prepare(photos: libraryPhotos, version: version)
                var storedFaceCount = 0
                for (photoIndex, photo) in libraryPhotos.enumerated() {
                    let photoFaces =
                        facePlacement == "measured"
                        ? Int(photo.localIdentifier).map { (facesByPhoto[$0] ?? []).map { faces[$0].face } } ?? []
                        : (0..<2).map { faces[(photoIndex * 2 + $0) % faces.count].face }
                    storedFaceCount += photoFaces.count
                    _ = try await store.faces(assetLocalIdentifier: photo.localIdentifier) { _ in photoFaces }
                }
                let (_, saveSeconds) = await timed { try? await store.save() }
                let (_, prepareSeconds) = await timed { await PhotoFacesStore(fileURL: storeFileURL).prepare(photos: libraryPhotos, version: version) }
                photoFacesStoreMetrics.append(
                    PhotoFacesStoreMetrics(
                        faces: facePlacement, photoCount: libraryPhotos.count, faceCount: storedFaceCount, saveSeconds: saveSeconds, prepareSeconds: prepareSeconds,
                        fileBytes: try storeFileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0))
                // 測った顔の数値を runner に残さない (顔の数値は測る間だけ扱う)
                try FileManager.default.removeItem(at: storeFileURL.deletingLastPathComponent())
            }
        }
    }
    let scanOrderMetrics = ["evenly", "taken"].flatMap { order in
        scannedFractions.map { fraction in
            let results = scanOrderResults[order]![fraction]!
            return ScanOrderMetrics(
                order: order, libraryPhotoCount: scanOrderLibraryPhotoCount, scannedFraction: fraction,
                scannedPhotos: Int((Double(min(tuning.facePhotoLimit, scanOrderLibraryPhotoCount)) * fraction).rounded(.up)),
                scannedDatasetPhotos: Double(results.map(\.scannedDataset).reduce(0, +)) / Double(results.count),
                foundRatio: results.map(\.found).reduce(0, +) / Double(results.count),
                shownPeople: Double(results.map(\.shown).reduce(0, +)) / Double(results.count),
                mixedClusters: Double(results.map(\.mixed).reduce(0, +)) / Double(results.count))
        }
    }

    // 束ねる計算の時間: 見つけた顔に小さな揺れを足して顔の数を増やし、アプリの groupFaces の時間を測る
    var scaleMetrics: [ScaleMetrics] = []
    var scaleGenerator = SeededGenerator(state: 92)
    // 20,000: owner の今年の写真の枚数 (issue #75) と同じ数の顔
    for faceCount in [1_000, 4_000, 10_000, 20_000] where !faces.isEmpty {
        let synthetic = (0..<faceCount).map { index in
            let source = faces[index % faces.count].face
            return DetectedFace(
                assetLocalIdentifier: "\(index)", feature: source.feature.map { $0 + Float.random(in: -0.05...0.05, using: &scaleGenerator) * abs($0) },
                boundingBox: source.boundingBox, sidePixels: tuning.minimumFaceSidePixels)
        }
        let (_, seconds) = await timed {
            groupFaces(
                faces: synthetic, minimumFaceSidePixels: tuning.minimumFaceSidePixels, sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount,
                peopleCount: tuning.peopleCount)
        }
        scaleMetrics.append(ScaleMetrics(method: "app groupFaces", faceCount: faceCount, seconds: seconds))
    }

    let summary = MeasurementSummary(
        photoCount: photos.count,
        photosWithFaces: Set(faces.map(\.photoIndex)).count,
        singleFacePhotos: facesByPhoto.values.filter { $0.count == 1 }.count,
        faceCount: faces.count,
        labeledFaceCount: faces.filter { $0.identity != nil }.count,
        droppedLabelCount: droppedLabelCount,
        medianLoadSeconds: median(values: photos.map(\.loadSeconds)),
        medianDetectSeconds: median(values: photos.map(\.detectSeconds)),
        medianFeatureSeconds: median(values: photos.map(\.featureSeconds)),
        appGroupFacesMatches: appGroupFacesMatches,
        clustering: clusteringMetrics,
        library: libraryMetrics,
        scale: scaleMetrics,
        scaling: scalingMetrics,
        similarity: similarityMetrics,
        detection: DetectionMetrics(
            appFaces: faces.count,
            rectangles1024Faces: photos.map(\.rectangles1024).reduce(0, +),
            photosWithoutAppFaces: photos.indices.filter { facesByPhoto[$0] == nil }.count,
            photosWithoutAppFacesButRectangles1024: photos.indices.filter { facesByPhoto[$0] == nil && photos[$0].rectangles1024 > 0 }.count,
            appFacesSmallerThan64: faces.filter { $0.face.sidePixels < 64 }.count
        ),
        gate: gateMetrics,
        scanOrder: scanOrderMetrics,
        loadRecapPeople: loadRecapPeopleMetrics,
        photoFacesStore: photoFacesStoreMetrics
    )
    try FileManager.default.createDirectory(at: resultDirectory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(summary).write(to: resultDirectory.appendingPathComponent("summary.json"))

    // 読むための表 (全部の数字は summary.json)
    var lines = [
        "写真 \(summary.photoCount) 枚 / 顔のある写真 \(summary.photosWithFaces) / 顔が 1 つの写真 \(summary.singleFacePhotos) / 顔 \(summary.faceCount) / 正解の付いた顔 \(summary.labeledFaceCount) (外した正解 \(droppedLabelCount))",
        String(format: "1 枚の中央値: 読む %.4f 秒 / 顔を見つける %.4f 秒 / 顔の数値 %.4f 秒", summary.medianLoadSeconds, summary.medianDetectSeconds, summary.medianFeatureSeconds),
        "アプリの groupFaces と同じ結果: \(appGroupFacesMatches)",
        "見落とし: アプリの顔 \(summary.detection.appFaces) (64 px 未満 \(summary.detection.appFacesSmallerThan64)) / 枠だけ 1024 \(summary.detection.rectangles1024Faces) / アプリで顔 0 の写真 \(summary.detection.photosWithoutAppFaces) (うち枠だけ 1024 で見つかる \(summary.detection.photosWithoutAppFacesButRectangles1024))",
        "",
        "最少 3 枚。各組: 出た人/出るべき人 混ざった束 同じ写真の顔が入った束 割れた余分な束",
        "",
        "| 束ね方 | all | A | B | ページのよく写る人 (all) |",
        "| --- | --- | --- | --- | --- |",
    ]
    for method in methods {
        let rows = ["all", "A", "B"].map { split in clusteringMetrics.first { $0.method == method.name && $0.split == split && $0.minimumPhotoCount == 3 }! }
        lines.append(
            "| \(method.name) | "
                + rows.map { "\($0.foundPeople)/\($0.expectedPeople) 混\($0.mixedClusters) 同\($0.samePhotoClusters) 割\($0.splitExtraClusters)" }.joined(separator: " | ")
                + " | \(rows[0].pageFrequentFound)/\(rows[0].pageFrequentTotal) |")
    }
    lines += ["", "| 正解の顔の大きさ | 別の人の組 | 最大 | " + reportedThresholds.map { "≥\($0) 別の組 / 同じ人の割合" }.joined(separator: " | ") + " |"]
    lines.append("| --- | ---: | ---: | " + reportedThresholds.map { _ in "---:" }.joined(separator: " | ") + " |")
    for row in similarityMetrics {
        lines.append(
            String(format: "| side>=%.0f | %d | %.3f | ", row.minimumFaceSide, row.differentPairs, row.maximumDifferentSimilarity)
                + reportedThresholds.map { String(format: "%d / %.2f", row.differentPairsAbove[$0]!, row.samePairRatioAbove[$0]!) }.joined(separator: " | ") + " |")
    }
    lines += ["", "| 写真の割合 | 顔の大きさ | 近さ | 顔の数 | 出た人の割合 | 混ざった束 | 同じ写真の顔が入った束 |", "| ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for row in scalingMetrics {
        lines.append(
            String(
                format: "| %.2f | %.0f | %.2f | %.0f | %.2f | %.1f | %.1f |", row.fraction, row.minimumFaceSide, row.threshold, row.faceCount, row.foundRatio, row.mixedClusters,
                row.samePhotoClusters))
    }
    lines += ["", "| 束ね方 | 写真ライブラリ | 顔を調べる上限 | 調べた写真の組の写真 | 出た人の割合 | ページのよく写る人 | 混ざった束 |", "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for row in libraryMetrics {
        lines.append(
            String(
                format: "| %@ | %d | %d | %.1f | %.2f | %.1f / %d | %.1f |", row.method, row.libraryPhotoCount, row.facePhotoLimit, row.scannedDatasetPhotos, row.foundRatio, row.pageFrequentFound,
                frequentIdentities.count, row.mixedClusters))
    }
    lines += [
        "", "顔があるかを先に見る (近さ \(tuning.sameFaceSimilarity)・\(Int(tuning.minimumFaceSidePixels)) px 未満を外す)", "",
        "| 先に見る画像の長辺 | 顔が無いとした写真 | うち束ねる大きさの顔がある写真 | その顔 | 束ねた人が同じ | 出た人の割合 | 混ざった束 | 読む秒 (中央値) | 見る秒 (中央値) |",
        "| ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |",
    ]
    for row in gateMetrics {
        lines.append(
            String(
                format: "| %d | %d | %d | %d | %@ | %.2f | %d | %.4f | %.4f |", row.longEdgePixels, row.skippedPhotos, row.skippedPhotosWithGroupedFaces, row.skippedGroupedFaces,
                String(row.groupingMatches), row.foundRatio, row.mixedClusters, row.medianLoadSeconds, row.medianDetectSeconds))
    }
    lines += [
        "", "調べる順 (写真ライブラリ \(scanOrderLibraryPhotoCount) 枚)", "",
        "| 順 | 調べた割合 | 調べた枚数 | 調べた写真の組の写真 | 出た人の割合 | ページに出る人 | 混ざった束 |", "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in scanOrderMetrics {
        lines.append(
            String(
                format: "| %@ | %.2f | %d | %.1f | %.2f | %.1f | %.1f |", row.order, row.scannedFraction, row.scannedPhotos, row.scannedDatasetPhotos, row.foundRatio, row.shownPeople,
                row.mixedClusters))
    }
    lines += ["", "| loadRecapPeople の種 | 途中の結果の回数 | 人が最初に出た時に調べた枚数 | 最後が groupFaces と同じ | 最後の人の枚数 |", "| ---: | ---: | ---: | --- | --- |"]
    for row in loadRecapPeopleMetrics {
        lines.append(
            "| \(row.seed) | \(row.peopleUpdates) | \(row.firstPersonScannedPhotos.map(String.init) ?? "-") | \(row.finalMatchesGroupFaces) | \(row.finalPhotoCounts.map(String.init).joined(separator: ", ")) |"
        )
    }
    lines += ["", "| 保存する顔 | 写真 | 顔 | 保存の秒 | 読み直しの秒 | ファイルのバイト数 |", "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for row in photoFacesStoreMetrics {
        lines.append(String(format: "| %@ | %d | %d | %.3f | %.3f | %d |", row.faces, row.photoCount, row.faceCount, row.saveSeconds, row.prepareSeconds, row.fileBytes))
    }
    lines += ["", "| 束ね方 | 顔の数 | 秒 |", "| --- | ---: | ---: |"]
    for row in scaleMetrics {
        lines.append(String(format: "| %@ | %d | %.3f |", row.method, row.faceCount, row.seconds))
    }
    let markdown = lines.joined(separator: "\n") + "\n"
    try Data(markdown.utf8).write(to: resultDirectory.appendingPathComponent("summary.md"))
    print(markdown)
}

try await measure(arguments: CommandLine.arguments)
