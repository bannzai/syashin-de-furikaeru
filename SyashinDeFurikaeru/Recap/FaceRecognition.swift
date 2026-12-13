import CoreGraphics
import CoreML
import Foundation
import Vision

/// 顔のモデル SFace が受け取る顔の画像の一辺 (ピクセル)。112: SFace の入力の大きさ (出どころとライセンスは assets/CREDITS.md)
nonisolated let sfaceInputSide = 112

/// SFace に渡す顔の 5 点 (画像の上で左の目・右の目・鼻・口の左端・口の右端) を、112 × 112 の画像のどこへ置くか。
/// OpenCV の FaceRecognizerSF.alignCrop が SFace に渡す前に揃える位置と同じ値 (opencv の modules/objdetect/src/face_recognize.cpp の dst)。
/// 揃える位置を変えると、同じ人の顔の数値が近くならず、実測 (issue #47) と違う結果になる
nonisolated let sfaceAlignedLandmarks: [CGPoint] = [
    CGPoint(x: 38.2946, y: 51.6963),
    CGPoint(x: 73.5318, y: 51.5014),
    CGPoint(x: 56.0252, y: 71.7366),
    CGPoint(x: 41.5493, y: 92.3655),
    CGPoint(x: 70.7299, y: 92.2041),
]

/// 写真の中で Vision が見つけた 1 つの顔の、枠と、向きを揃えるための 5 点
nonisolated struct VisionFace: Equatable, Sendable {
    /// 顔の枠。写真の幅と高さをそれぞれ 1 とした割合で、左上が原点
    let boundingBox: CGRect
    /// 画像の上で左の瞳・右の瞳・鼻の点の重心・口の左端・口の右端 (ピクセル。左上が原点)
    let landmarks: [CGPoint]
}

/// image (向きを反映した写真) の顔を Vision の VNDetectFaceLandmarksRequest で見つけ、顔ごとの枠と 5 点を返す。
/// 目鼻の位置が取れなかった顔は返さない (向きを揃えられず、数値が実測と違うものになるため)。Vision が失敗した時は Vision のエラーを投げる。
/// 5 点は Vision の瞳・鼻・唇の外側の点から作る。この作り方は、OpenCV の顔の検出の 5 点に最も近かった組み合わせ (issue #47 の実測)
nonisolated func detectVisionFaces(image: CGImage) async throws -> [VisionFace] {
    try await onVisionQueue {
        let request = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        let size = CGSize(width: image.width, height: image.height)
        return (request.results ?? []).compactMap { face in
            guard let landmarks = face.landmarks,
                let leftPupil = landmarks.leftPupil, let rightPupil = landmarks.rightPupil,
                let nose = landmarks.nose, let outerLips = landmarks.outerLips
            else { return nil }
            return visionFace(
                boundingBox: face.boundingBox,
                leftPupil: leftPupil.pointsInImage(imageSize: size),
                rightPupil: rightPupil.pointsInImage(imageSize: size),
                nose: nose.pointsInImage(imageSize: size),
                outerLips: outerLips.pointsInImage(imageSize: size),
                imageHeight: size.height
            )
        }
    }
}

/// image に Vision の VNDetectFaceRectanglesRequest で顔の枠が 1 つ以上見つかるかを返す。目鼻の位置と顔の数値は求めない
/// (顔の数値を求める大きさで読む前に、小さい画像で顔の無い写真を見切るため)。Vision が失敗した時は Vision のエラーを投げる
nonisolated func imageHasFaceRectangle(image: CGImage) async throws -> Bool {
    try await onVisionQueue {
        let request = VNDetectFaceRectanglesRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        return !(request.results ?? []).isEmpty
    }
}

/// Vision の同期の処理 (VNImageRequestHandler.perform) を動かすキュー
nonisolated private let visionQueue = DispatchQueue(label: "com.bannzai.syashin-de-furikaeru.vision", attributes: .concurrent)

/// operation を visionQueue で動かし、終わるまで呼んだ側のスレッドを塞がずに待って結果を返す。
/// VNImageRequestHandler.perform は、Vision の中のキューに積んだ処理が終わるまで呼んだスレッドを塞ぐ。Swift Concurrency のスレッドの数はコアの数ほどで増えないため、
/// 同時に呼ぶ数がそれに届くと中の処理にスレッドが回らず、全部が止まったままになる (https://forums.swift.org/t/cooperative-pool-deadlock-when-calling-into-an-opaque-subsystem/70685 )。
/// 同時に積む数は、呼ぶ側が絞る (tuning.concurrentScanCount)
nonisolated private func onVisionQueue<Value: Sendable>(operation: @escaping @Sendable () throws -> Value) async throws -> Value {
    try await withCheckedThrowingContinuation { continuation in
        visionQueue.async {
            continuation.resume(with: Result { try operation() })
        }
    }
}

/// Vision が返した 1 つの顔の枠 boundingBox (写真の幅と高さを 1 とした割合) と目鼻の点 (ピクセル) を、左上を原点にした VisionFace にする。
/// 点と枠は Vision の座標 (左下が原点) で受け取る。高さ imageHeight の写真の上下を反転して左上を原点にする。
/// 瞳は x の小さい方を先 (画像の上で左) にし、口は唇の外側の点の左端と右端を使う。唇の点が 1 つも無い時は nil
nonisolated func visionFace(
    boundingBox: CGRect,
    leftPupil: [CGPoint],
    rightPupil: [CGPoint],
    nose: [CGPoint],
    outerLips: [CGPoint],
    imageHeight: CGFloat
) -> VisionFace? {
    let flipped = { (points: [CGPoint]) in points.map { CGPoint(x: $0.x, y: imageHeight - $0.y) } }
    let pupils = [centroid(points: flipped(leftPupil)), centroid(points: flipped(rightPupil))].sorted { $0.x < $1.x }
    let lips = flipped(outerLips)
    guard let lipsLeft = lips.min(by: { $0.x < $1.x }), let lipsRight = lips.max(by: { $0.x < $1.x }) else { return nil }
    return VisionFace(
        boundingBox: CGRect(x: boundingBox.minX, y: 1 - boundingBox.maxY, width: boundingBox.width, height: boundingBox.height),
        landmarks: [pupils[0], pupils[1], centroid(points: flipped(nose)), lipsLeft, lipsRight]
    )
}

/// points の重心。空の時は原点
nonisolated func centroid(points: [CGPoint]) -> CGPoint {
    guard !points.isEmpty else { return .zero }
    return CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count), y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
}

/// source の点を destination の点へ写す、拡大縮小・回転・平行移動だけの変換のうち、写した点と destination の点のずれの二乗の和が最も小さいもの。
/// 点の数が違う時・点が 1 つ以下の時・source の点が全部同じ位置の時は nil。
/// OpenCV の FaceRecognizerSF.alignCrop が使う変換 (Umeyama の方法。鏡に映す変換を含まない) と同じものを、2 次元の式で求める
nonisolated func similarityTransform(source: [CGPoint], destination: [CGPoint]) -> CGAffineTransform? {
    guard source.count == destination.count, source.count > 1 else { return nil }
    let sourceCenter = centroid(points: source)
    let destinationCenter = centroid(points: destination)
    var dot = 0.0
    var cross = 0.0
    var sourceNorm = 0.0
    for (s, d) in zip(source, destination) {
        let sx = s.x - sourceCenter.x
        let sy = s.y - sourceCenter.y
        let dx = d.x - destinationCenter.x
        let dy = d.y - destinationCenter.y
        dot += sx * dx + sy * dy
        cross += sx * dy - sy * dx
        sourceNorm += sx * sx + sy * sy
    }
    guard sourceNorm > 0 else { return nil }
    let a = dot / sourceNorm
    let b = cross / sourceNorm
    return CGAffineTransform(a: a, b: b, c: -b, d: a, tx: destinationCenter.x - (a * sourceCenter.x - b * sourceCenter.y), ty: destinationCenter.y - (b * sourceCenter.x + a * sourceCenter.y))
}

/// 画像の画素 (1 画素 4 バイトの RGBA。上の行から並ぶ)
nonisolated struct RGBAPixels: Sendable {
    /// 画素の値。width × height × 4 個
    let bytes: [UInt8]
    /// 幅 (ピクセル)
    let width: Int
    /// 高さ (ピクセル)
    let height: Int
}

/// image を sRGB の RGBA の画素にして返す。画素を作れない時は nil
nonisolated func rgbaPixels(image: CGImage) -> RGBAPixels? {
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    return bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard
            let context = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    } ? RGBAPixels(bytes: bytes, width: image.width, height: image.height) : nil
}

/// pixels の顔を、landmarks (VisionFace.landmarks の 5 点) が sfaceAlignedLandmarks に重なるように 112 × 112 へ写し、SFace の入力 (赤・緑・青の順の 3 枚の面。値は 0〜255) にして返す。
/// 写した先の画素は、元の画像の 4 つの画素から位置で重みを付けて混ぜる。元の画像の外に当たる画素は 0。
/// OpenCV の warpAffine (線形の補間・外は 0) と同じ作り方にする (実測した数値と同じになるようにするため)。5 点で変換を求められない時と、5 点が壊れていて 112 × 112 の隅が画像から Int32 で表せないほど離れた所に写る時は nil
nonisolated func sfaceInput(pixels: RGBAPixels, landmarks: [CGPoint]) -> [Float]? {
    guard let transform = similarityTransform(source: landmarks, destination: sfaceAlignedLandmarks) else { return nil }
    let inverse = transform.inverted()
    let side = sfaceInputSide
    // 写る先は隅で最も遠くなるため、隅だけを見る。Vision が返す目鼻の点が壊れていることがあり (simulator の計測で、写る先が Int の範囲を外れてアプリが落ちた。issue #110)、整数にする前に外す
    guard
        [(0, 0), (side, 0), (0, side), (side, side)].allSatisfy({ x, y in
            let corner = CGPoint(x: x, y: y).applying(inverse)
            return Int32(exactly: corner.x.rounded(.down)) != nil && Int32(exactly: corner.y.rounded(.down)) != nil
        })
    else { return nil }
    var input = [Float](repeating: 0, count: 3 * side * side)
    for y in 0..<side {
        for x in 0..<side {
            let source = CGPoint(x: x, y: y).applying(inverse)
            let x0 = Int(source.x.rounded(.down))
            let y0 = Int(source.y.rounded(.down))
            let fx = Float(source.x) - Float(x0)
            let fy = Float(source.y) - Float(y0)
            for channel in 0..<3 {
                /// 元の画像の (x, y) の画素の、今の色の値。画像の外は 0
                func value(x: Int, y: Int) -> Float {
                    guard x >= 0, y >= 0, x < pixels.width, y < pixels.height else { return 0 }
                    return Float(pixels.bytes[(y * pixels.width + x) * 4 + channel])
                }
                input[channel * side * side + y * side + x] =
                    value(x: x0, y: y0) * (1 - fx) * (1 - fy) + value(x: x0 + 1, y: y0) * fx * (1 - fy) + value(x: x0, y: y0 + 1) * (1 - fx) * fy
                    + value(x: x0 + 1, y: y0 + 1) * fx * fy
            }
        }
    }
    return input
}

/// アプリに同梱した顔のモデル SFace (SFace.mlpackage を Xcode がコンパイルした SFace.mlmodelc)。読み込みは最初に使う時に 1 回だけ行う。
/// MLModel を同時に複数のタスクから呼ばないよう actor にする
actor SFaceModel {
    /// 読み込んだモデル。まだ読んでいない時は nil
    private var model: MLModel?
    /// モデルを読み込む場所
    private let modelURL: URL?

    /// modelURL のコンパイル済みのモデルを使う。既定はアプリに同梱した SFace.mlmodelc (テストと macOS での実測はほかの場所のモデルを渡すため引数にする)
    init(modelURL: URL? = Bundle.main.url(forResource: "SFace", withExtension: "mlmodelc")) {
        self.modelURL = modelURL
    }

    /// input (sfaceInput が返す 3 × 112 × 112 の値) の顔の数値 (128 個) を返す。モデルを読めない・計算できない時は nil
    func feature(input: [Float]) -> [Float]? {
        guard let model = loadedModel(),
            let array = try? MLMultiArray(shape: [1, 3, NSNumber(value: sfaceInputSide), NSNumber(value: sfaceInputSide)], dataType: .float32)
        else { return nil }
        array.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in
            for index in input.indices where index < buffer.count {
                buffer[index] = input[index]
            }
        }
        guard let output = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input": array])),
            let feature = output.featureValue(for: "feature")?.multiArrayValue
        else { return nil }
        return (0..<feature.count).map { feature[$0].floatValue }
    }

    /// モデルを読めるか。読めなかった時は、次に聞かれた時に読み直す
    func canLoad() -> Bool {
        loadedModel() != nil
    }

    /// 読み込んだモデル。まだ読んでいなければ読む
    private func loadedModel() -> MLModel? {
        if let model {
            return model
        }
        guard let modelURL else { return nil }
        model = try? MLModel(contentsOf: modelURL)
        return model
    }
}

/// 顔を調べられなかった理由。投げた時は、写真に顔が無いのではなく調べ損ねたことを表す
enum FaceDetectionError: Error {
    /// 写真の画素を読めなかった
    case unreadablePixels
    /// 顔のモデルを読めない・顔の数値を計算できなかった
    case unavailableFeature
}

/// image (写真ライブラリの識別子 assetLocalIdentifier の写真) の顔を Vision で見つけ、顔ごとに SFace の数値を出して返す。
/// 調べ損ねた時 (Vision の失敗・画素を読めない・顔のモデルを使えない) は投げ、顔が無かった時の空と分ける (調べ損ねた結果を覚えて、次に開いた時に調べ直さなくなるのを防ぐため)。
/// 写真と顔の数値は端末の中だけで扱い、端末の外へ送らない。timingRecorder がある時は、顔と目鼻を見つける段 (faceLandmarks) と顔の数値を求める段 (faceFeatures) の時間を記録する
nonisolated func detectFaces(image: CGImage, assetLocalIdentifier: String, model: SFaceModel, timingRecorder: RecapTimingRecorder? = nil) async throws -> [DetectedFace] {
    guard await model.canLoad() else { throw FaceDetectionError.unavailableFeature }
    let visionFaces = try await measured(recorder: timingRecorder, stage: .faceLandmarks) { try await detectVisionFaces(image: image) }
    return try await measured(recorder: timingRecorder, stage: .faceFeatures) {
        guard let pixels = rgbaPixels(image: image) else { throw FaceDetectionError.unreadablePixels }
        return try await detectedFaces(visionFaces: visionFaces, image: image, pixels: pixels, assetLocalIdentifier: assetLocalIdentifier, model: model)
    }
}

/// visionFaces (image の中に Vision が見つけた顔) ごとに、pixels (image の画素) から model で SFace の数値を出し、DetectedFace にして返す。
/// 目鼻の点が揃わず向きを揃えられない顔は飛ばす。顔の数値を計算できなかった時は FaceDetectionError.unavailableFeature を投げる
nonisolated func detectedFaces(
    visionFaces: [VisionFace], image: CGImage, pixels: RGBAPixels, assetLocalIdentifier: String, model: SFaceModel
) async throws -> [DetectedFace] {
    var faces: [DetectedFace] = []
    for face in visionFaces {
        guard let input = sfaceInput(pixels: pixels, landmarks: face.landmarks) else { continue }
        guard let feature = await model.feature(input: input) else { throw FaceDetectionError.unavailableFeature }
        faces.append(
            DetectedFace(
                assetLocalIdentifier: assetLocalIdentifier, feature: feature, boundingBox: face.boundingBox,
                sidePixels: faceSidePixels(boundingBox: face.boundingBox, imageWidth: image.width, imageHeight: image.height)))
    }
    return faces
}

/// 幅 imageWidth・高さ imageHeight の画像の上で、boundingBox (写真に対する割合) の顔の枠の長い辺が何ピクセルか
nonisolated func faceSidePixels(boundingBox: CGRect, imageWidth: Int, imageHeight: Int) -> Double {
    max(boundingBox.width * Double(imageWidth), boundingBox.height * Double(imageHeight))
}

/// 顔の切り抜きの、顔の枠に対する大きさの比。1.6: 顔の枠 (眉から顎まで) の周りに髪と輪郭が入り、丸く切り抜いても顔が欠けない見当
nonisolated let faceCropScale = 1.6

/// 幅 imageWidth・高さ imageHeight の画像から、boundingBox (写真に対する割合。左上が原点) の顔を切り抜く正方形 (ピクセル)。
/// 一辺は顔の枠の長い辺の faceCropScale 倍 (画像の短い辺を超えない) で、中心は顔の枠の中心。画像からはみ出す時は、はみ出さない位置まで動かす
nonisolated func faceCropRect(boundingBox: CGRect, imageWidth: Int, imageHeight: Int) -> CGRect {
    let width = CGFloat(imageWidth)
    let height = CGFloat(imageHeight)
    let side = min(max(boundingBox.width * width, boundingBox.height * height) * faceCropScale, width, height)
    return CGRect(
        x: min(max(boundingBox.midX * width - side / 2, 0), width - side),
        y: min(max(boundingBox.midY * height - side / 2, 0), height - side),
        width: side,
        height: side
    ).integral
}

/// image (向きを反映した写真) から face の顔を faceCropRect で切り抜いて返す。切り抜けない時は nil
nonisolated func croppedFaceImage(image: CGImage, face: DetectedFace) -> CGImage? {
    image.cropping(to: faceCropRect(boundingBox: face.boundingBox, imageWidth: image.width, imageHeight: image.height))
}

/// 顔を調べる時に読む写真の長辺のピクセル数。
/// 1024: 顔のモデルが受け取る顔は 112 ピクセル四方で、長辺の 1/10 ほどの大きさで写った顔 (数人で撮った写真の顔) でも 100 ピクセルほどになる大きさ。
/// 人のページの丸 (いちばん大きくて画面の幅の 34%) に入れる切り抜きにも同じ大きさで読む。iPhone で 1 枚を読んで調べる時間は実測していない
nonisolated let facePhotoLongEdgePixels = 1024
