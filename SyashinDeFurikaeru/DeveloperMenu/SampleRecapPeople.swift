import CoreGraphics
import Foundation

/// 開発者メニューの見本の写真に写っているものとする人の組。見本の写真には人が写っていない (実在の人の写真を同梱しない) ため、
/// 顔を見つける処理 (RecapSources.detectFaces) と顔の切り抜き (RecapSources.loadFaceImage) だけをこの組の見本の顔と顔の絵に差し替え、写真の選び方と人ごとの束ね方 (loadRecapPeople) は本物と同じものを通す
nonisolated enum SampleRecapPeopleSet: String, CaseIterable, Sendable {
    /// モックの「04 人」の 6 人
    case mock
    /// 調整する値の既定の人数 (RecapTuning.peopleCount) より多い 10 人 (いちばん多い時にページからはみ出さないかを確かめるため)
    case maximum
    /// 誰も写っていない (人のページが出ない時を確かめるため)
    case noPeople

    /// 組の人ごとの、何枚に 1 枚の写真に写っているか。前の人ほど多く写る (人のページの丸の大きさの順を確かめるため)。
    /// 2・3・4・6・9・15: 今年の写真から顔を調べる写真を選んだ時に、モックの丸のように枚数の差がはっきり出る間隔。
    /// 2 から 11 まで 1 ずつ: 10 人の枚数が少しずつ違い、丸の大きさの順が 10 人とも決まる間隔
    var photoIntervals: [Int] {
        switch self {
        case .mock:
            [2, 3, 4, 6, 9, 15]
        case .maximum:
            [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
        case .noPeople:
            []
        }
    }
}

/// 見本の写真 assetLocalIdentifier (「sample-<月>-<月の中の番号>」) に写っているものとする peopleSet の人の顔。
/// 人ごとに、写真の通し番号 (月 × 100000 + 月の中の番号) が photoIntervals で割り切れる写真に写る。
/// 顔の数値は人ごとに別の向きの 128 個の数値 (同じ人どうしは類似度 1、別の人どうしは 0) で、顔の枠は前の人ほど大きい (いちばん小さい顔も、顔を調べる正方形の画像の上で一辺 100 ピクセルを超える)。
/// 見本の形でない識別子は誰も写っていないものとして空を返す
nonisolated func sampleRecapFaces(assetLocalIdentifier: String, peopleSet: SampleRecapPeopleSet) -> [DetectedFace] {
    let parts = assetLocalIdentifier.split(separator: "-")
    guard parts.count == 3, parts[0] == "sample", let month = Int(parts[1]), let index = Int(parts[2]) else { return [] }
    // 100000: 見本の 1 か月の写真の枚数 (いちばん多い見本で 1 万枚ほど) より大きくし、別の月の写真と通し番号が重ならないようにする
    let serial = month * 100_000 + index
    return peopleSet.photoIntervals.enumerated().compactMap { person, interval in
        guard serial % interval == 0 else { return nil }
        // 0.3・0.02: いちばん前の人の顔が写真の幅の 30% で、後の人ほど 2% ずつ小さい
        let side = 0.3 - Double(person) * 0.02
        return DetectedFace(
            assetLocalIdentifier: assetLocalIdentifier,
            feature: (0..<128).map { $0 == person ? 1 : 0 },
            boundingBox: CGRect(x: 0.1, y: 0.1, width: side, height: side),
            sidePixels: side * Double(facePhotoLongEdgePixels)
        )
    }
}

/// 見本の顔 face の切り抜きとして見せる、単純な図形で描いた顔の絵 (実在の人の写真を同梱しないため)。
/// 人 (顔の数値の 1 の位置) ごとに地の色を変え、丸い顔・2 つの目・笑った口を描く。描けなかった時は nil
nonisolated func sampleRecapFaceImage(face: DetectedFace) -> CGImage? {
    // 256: 人のページのいちばん大きい丸 (モックの 132 ポイント) を 3 倍の画面で描いても粗く見えない大きさの見当
    let side = 256
    guard
        let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { return nil }
    // 地の色: 人ごとに色相を 0.13 ずつずらす (8 人が見分けられる間隔の見当)
    let hue = CGFloat(face.feature.firstIndex(of: 1) ?? 0) * 0.13
    context.setFillColor(CGColor(red: 0.5 + 0.5 * cos(hue * 2 * .pi), green: 0.5 + 0.5 * cos((hue - 1.0 / 3) * 2 * .pi), blue: 0.5 + 0.5 * cos((hue - 2.0 / 3) * 2 * .pi), alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    // 顔・目・口の大きさと位置は 256 の画像に対する見当で、顔が丸の中に収まり目と口が見分けられる
    context.setFillColor(CGColor(red: 1, green: 0.86, blue: 0.72, alpha: 1))
    context.fillEllipse(in: CGRect(x: 48, y: 40, width: 160, height: 176))
    context.setFillColor(CGColor(red: 0.04, green: 0.04, blue: 0.04, alpha: 1))
    context.fillEllipse(in: CGRect(x: 92, y: 132, width: 20, height: 24))
    context.fillEllipse(in: CGRect(x: 144, y: 132, width: 20, height: 24))
    context.setStrokeColor(CGColor(red: 0.04, green: 0.04, blue: 0.04, alpha: 1))
    context.setLineWidth(8)
    context.setLineCap(.round)
    context.addArc(center: CGPoint(x: 128, y: 104), radius: 32, startAngle: .pi * 1.15, endAngle: .pi * 1.85, clockwise: false)
    context.strokePath()
    return context.makeImage()
}
