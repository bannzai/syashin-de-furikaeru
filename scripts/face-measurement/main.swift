import Accelerate
import CoreGraphics
import Foundation
import ImageIO

// 一緒に写った人のページの顔の束ね方を、人ごとの正解が分かる写真の組で測るコマンド。
// アプリの FaceRecognition.swift・RecapPeople.swift などと一緒にビルドし (run.sh)、アプリと同じ顔の検出・顔の数値・写真の選び方を使う。
// 写真と顔の数値はこのプロセスの中だけで扱い、書き出すのは測った数字だけ (人の名前・写真・顔の数値を書かない)。
//
// 使い方: face-measurement <写真のディレクトリ> <dataset.json> <SFace.mlmodelc> <結果のディレクトリ> [--max-photos-per-person <n>]

/// 測る写真の組 (build-dataset.py が書く dataset.json) の形
nonisolated struct MeasurementDataset: Decodable {
    /// 人ごとの写真。写真のファイル名の <人の番号> はこの並びの番号
    let people: [MeasurementPerson]
}

/// 測る写真の組の 1 人
nonisolated struct MeasurementPerson: Decodable {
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
}

/// 見つけた顔 1 つ
nonisolated struct MeasuredFace {
    /// アプリの顔の検出が返した顔
    let face: DetectedFace
    /// 顔が写っている写真の番号 (photos の番号)
    let photoIndex: Int
    /// 正解の人 (dataset.json の people の番号)。顔が 1 つだけの写真の顔で、同じ人の顔と似ていると確かめられたものだけに付く。それ以外は nil
    var identity: Int?
    /// 顔の枠の長い辺 (ピクセル)
    let sidePixels: Double
    /// 長さを 1 にした顔の数値
    let unit: [Float]
}

/// 1 つの束ね方を測った結果
nonisolated struct ClusteringMetrics: Encodable {
    /// 束ね方の名前と値
    let method: String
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
    /// アプリの groupFaces とこのコマンドの束ね方 (今の作り) で、出る人の枚数が同じだったか
    let appGroupFacesMatches: Bool
    /// 束ね方ごとの結果
    let clustering: [ClusteringMetrics]
    /// 写真ライブラリの大きさと顔を調べる上限ごとの結果
    let library: [LibraryMetrics]
    /// 束ねる計算の時間
    let scale: [ScaleMetrics]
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

/// 2 つの長さ 1 の数値のコサイン類似度
nonisolated func cosine(first: [Float], second: [Float]) -> Float {
    var result: Float = 0
    vDSP_dotpr(first, 1, second, 1, &result, vDSP_Length(min(first.count, second.count)))
    return result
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

/// clusters の束の中心 (長さ 1 の数値の平均を長さ 1 にしたもの) どうしの類似度が threshold 以上の束をつなぐことを、つなぐ束が無くなるまで繰り返す
nonisolated func centroidMerge(clusters: [[Int]], threshold: Float, faces: [MeasuredFace]) -> [[Int]] {
    var current = clusters
    while true {
        let centroids = current.map { members in
            unitVector(feature: members.dropFirst().reduce(faces[members[0]].unit) { sum, index in vDSP.add(sum, faces[index].unit) })
        }
        var parents = Array(current.indices)
        var merged = false
        for first in current.indices {
            for second in current.indices where second > first && cosine(first: centroids[first], second: centroids[second]) >= threshold {
                let firstRoot = root(parents: &parents, index: first)
                let secondRoot = root(parents: &parents, index: second)
                if firstRoot != secondRoot {
                    parents[firstRoot] = secondRoot
                    merged = true
                }
            }
        }
        guard merged else { return current }
        current = Dictionary(grouping: current.indices) { root(parents: &parents, index: $0) }.values.map { $0.flatMap { current[$0] } }
    }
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
        pageMixedClusters: page.filter(\.mixed).count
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

    var photos: [MeasuredPhoto] = []
    var faces: [MeasuredFace] = []
    for (personIndex, person) in dataset.people.enumerated() {
        for fileIndex in person.files.indices.prefix(maxPhotosPerPerson) {
            let identifier = String(format: "%03d-%03d.jpg", personIndex, fileIndex)
            let (image, loadSeconds) = await timed { loadImage(url: imageDirectory.appendingPathComponent(identifier), longEdgePixels: longEdgePixels) }
            guard let image, let pixels = rgbaPixels(image: image) else { continue }
            let (visionFaces, detectSeconds) = await timed { detectVisionFaces(image: image) }
            let (detected, featureSeconds) = await timed {
                var detected: [DetectedFace] = []
                for face in visionFaces {
                    guard let input = sfaceInput(pixels: pixels, landmarks: face.landmarks), let feature = await model.feature(input: input) else { continue }
                    detected.append(DetectedFace(assetLocalIdentifier: identifier, feature: feature, boundingBox: face.boundingBox))
                }
                return detected
            }
            for face in detected {
                faces.append(
                    MeasuredFace(
                        face: face,
                        photoIndex: photos.count,
                        identity: detected.count == 1 ? personIndex : nil,
                        sidePixels: max(face.boundingBox.width * Double(image.width), face.boundingBox.height * Double(image.height)),
                        unit: unitVector(feature: face.feature)
                    ))
            }
            photos.append(
                MeasuredPhoto(
                    identifier: identifier, personIndex: personIndex, loadSeconds: loadSeconds, detectSeconds: detectSeconds, featureSeconds: featureSeconds,
                    longEdgePixels: Double(max(image.width, image.height))))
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

    // 束ね方の候補。今の作り (single 0.40、顔の大きさで外さない) が基準
    var methods: [ClusteringMethod] = []
    for hundredths in stride(from: 30, through: 50, by: 2) {
        let threshold = Float(hundredths) / 100
        for minimumFaceSide in [0.0, 32, 48, 64] {
            methods.append(
                ClusteringMethod(name: String(format: "single t=%.2f side>=%.0f", threshold, minimumFaceSide), minimumFaceSide: minimumFaceSide) {
                    singleLinkage(members: $0, threshold: threshold, similarities: similarities, faceCount: faces.count)
                })
        }
    }
    for coreThreshold in [Float(0.40), 0.45, 0.50] {
        for mergeThreshold in [Float(0.35), 0.40, 0.45, 0.50, 0.55, 0.60] {
            for minimumFaceSide in [0.0, 48] {
                methods.append(
                    ClusteringMethod(name: String(format: "core t=%.2f + centroid t=%.2f side>=%.0f", coreThreshold, mergeThreshold, minimumFaceSide), minimumFaceSide: minimumFaceSide) {
                        centroidMerge(clusters: singleLinkage(members: $0, threshold: coreThreshold, similarities: similarities, faceCount: faces.count), threshold: mergeThreshold, faces: faces)
                    })
            }
        }
    }
    for threshold in [Float(0.20), 0.25, 0.30, 0.35, 0.40] {
        methods.append(
            ClusteringMethod(name: String(format: "average t=%.2f side>=0", threshold), minimumFaceSide: 0) {
                averageLinkage(members: $0, threshold: threshold, similarities: similarities, faceCount: faces.count)
            })
    }

    var clusteringMetrics: [ClusteringMetrics] = []
    for method in methods {
        let clusters = method.cluster(allFaces.filter { faces[$0].sidePixels >= method.minimumFaceSide })
        for minimumPhotoCount in [2, 3] {
            clusteringMetrics.append(
                evaluate(
                    method: method.name, clusters: clusters, faces: faces,
                    expectedIdentities: identitiesWithPhotos(members: allFaces, faces: faces, minimumPhotoCount: minimumPhotoCount),
                    frequentIdentities: frequentIdentities, minimumPhotoCount: minimumPhotoCount, peopleCount: tuning.peopleCount))
        }
    }

    // 今の作りの束ね方がアプリの groupFaces と同じ結果になることを確かめる (このコマンドの束ね方で測った数字が、アプリの数字であるため)
    let appGroupFacesMatches =
        groupFaces(faces: faces.map(\.face), sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: Int.max).map(\.photoCount)
        == singleLinkage(members: allFaces, threshold: Float(tuning.sameFaceSimilarity), similarities: similarities, faceCount: faces.count)
        .map { Set($0.map { faces[$0].photoIndex }).count }.filter { $0 >= tuning.minimumPersonPhotoCount }.sorted(by: >)

    // 写真ライブラリの中の写真の組: 写真の組の写真を、顔の無い写真と混ぜて 1 年に散らし、アプリの facePhotoAssetLocalIdentifiers で調べる写真を選ぶ
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    // 2026: 写真の撮影日時を置く年。どの年でも結果は同じ
    let year = 2026
    let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
    let expectedInLibrary = identitiesWithPhotos(members: allFaces, faces: faces, minimumPhotoCount: 3)
    let facesByPhoto = Dictionary(grouping: allFaces) { faces[$0].photoIndex }
    let libraryMethods = [
        methods.first { $0.name == String(format: "single t=%.2f side>=0", tuning.sameFaceSimilarity) }!
    ] + methods.filter { $0.name.hasPrefix("core t=0.45 + centroid t=0.50") }
    var libraryMetrics: [LibraryMetrics] = []
    for method in libraryMethods {
        for libraryPhotoCount in [photos.count, 5_000, 20_000] {
            // 300 は今の上限、写真ライブラリの枚数は全部を調べる時
            for limit in Set([300, 1_000, 3_000, 10_000].filter { $0 < libraryPhotoCount } + [libraryPhotoCount]).sorted() {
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
                    let members = scanned.flatMap { facesByPhoto[$0] ?? [] }.filter { faces[$0].sidePixels >= method.minimumFaceSide }
                    let metrics = evaluate(
                        method: method.name, clusters: members.isEmpty ? [] : method.cluster(members), faces: faces, expectedIdentities: expectedInLibrary,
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

    // 束ねる計算の時間: 見つけた顔に小さな揺れを足して顔の数を増やし、アプリの groupFaces の時間を測る
    var scaleMetrics: [ScaleMetrics] = []
    var scaleGenerator = SeededGenerator(state: 92)
    for faceCount in [1_000, 2_000, 4_000] where !faces.isEmpty {
        let synthetic = (0..<faceCount).map { index in
            let source = faces[index % faces.count].face
            return DetectedFace(
                assetLocalIdentifier: "\(index)", feature: source.feature.map { $0 + Float.random(in: -0.05...0.05, using: &scaleGenerator) * abs($0) },
                boundingBox: source.boundingBox)
        }
        let (_, seconds) = await timed {
            groupFaces(faces: synthetic, sameFaceSimilarity: tuning.sameFaceSimilarity, minimumPhotoCount: tuning.minimumPersonPhotoCount, peopleCount: tuning.peopleCount)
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
        scale: scaleMetrics
    )
    try FileManager.default.createDirectory(at: resultDirectory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(summary).write(to: resultDirectory.appendingPathComponent("summary.json"))

    // 読むための表: 今の作りと、混ざった束が 0 の束ね方のうち出た人の割合の高い 15 個
    var lines = [
        "写真 \(summary.photoCount) 枚 / 顔のある写真 \(summary.photosWithFaces) / 顔が 1 つの写真 \(summary.singleFacePhotos) / 顔 \(summary.faceCount) / 正解の付いた顔 \(summary.labeledFaceCount) (外した正解 \(droppedLabelCount))",
        String(format: "1 枚の中央値: 読む %.4f 秒 / 顔を見つける %.4f 秒 / 顔の数値 %.4f 秒", summary.medianLoadSeconds, summary.medianDetectSeconds, summary.medianFeatureSeconds),
        "アプリの groupFaces と同じ結果: \(appGroupFacesMatches)",
        "",
        "| 束ね方 | 最少の枚数 | 出た人 / 出るべき人 | 割合 | 割れた余分な束 | 混ざった束 (顔) | 出た束 | 正解の無い束 | ページのよく写る人 | ページの混ざった束 |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    let baselineName = String(format: "single t=%.2f side>=0", tuning.sameFaceSimilarity)
    for row: ClusteringMetrics in [
        clusteringMetrics.filter { $0.method == baselineName },
        Array(clusteringMetrics.filter { $0.mixedClusters == 0 && $0.method != baselineName }.sorted { ($1.foundRatio, -$1.splitExtraClusters) < ($0.foundRatio, -$0.splitExtraClusters) }.prefix(15)),
        Array(clusteringMetrics.filter { $0.mixedClusters > 0 }.sorted { $0.foundRatio > $1.foundRatio }.prefix(5)),
    ].joined() {
        lines.append(
            String(
                format: "| %@ | %d | %d / %d | %.2f | %d | %d (%d) | %d | %d | %d / %d | %d |", row.method, row.minimumPhotoCount, row.foundPeople, row.expectedPeople, row.foundRatio,
                row.splitExtraClusters, row.mixedClusters, row.mixedFaces, row.shownClusters, row.unlabeledClusters, row.pageFrequentFound, row.pageFrequentTotal, row.pageMixedClusters))
    }
    lines += ["", "| 束ね方 | 写真ライブラリ | 顔を調べる上限 | 調べた写真の組の写真 | 出た人の割合 | ページのよく写る人 | 混ざった束 |", "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for row in libraryMetrics {
        lines.append(
            String(
                format: "| %@ | %d | %d | %.1f | %.2f | %.1f / %d | %.1f |", row.method, row.libraryPhotoCount, row.facePhotoLimit, row.scannedDatasetPhotos, row.foundRatio, row.pageFrequentFound,
                frequentIdentities.count, row.mixedClusters))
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
