import CoreGraphics
import Foundation

/// 開発者メニューの見本の写真に写っているものとする人の組。見本の写真には人が写っていない (実在の人の写真を同梱しない) ため、
/// 顔を見つける処理 (RecapSources.detectFaces) だけをこの組の見本の顔に差し替え、写真の選び方と人ごとの束ね方 (loadRecapPeople) は本物と同じものを通す
nonisolated enum SampleRecapPeopleSet: String, CaseIterable, Sendable {
    /// モックの「04 人」の 6 人
    case mock
    /// 調整する値の既定の人数 (RecapTuning.peopleCount) より多い 10 人 (いちばん多い時にページからはみ出さないかを確かめるため)
    case maximum
    /// 誰も写っていない (人のページが出ない時を確かめるため)
    case noPeople

    /// 組の人ごとの、何枚に 1 枚の写真に写っているか。前の人ほど多く写る (人のページの丸の大きさの順を確かめるため)。
    /// 2・3・4・6・9・15: 今年の写真から顔を調べる写真を選んだ時に、モックの丸のように枚数の差がはっきり出る間隔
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
/// 人ごとに、写真の通し番号 (月 × 1000 + 月の中の番号) が photoIntervals で割り切れる写真に写る。
/// 顔の数値は人ごとに別の向きの 128 個の数値 (同じ人どうしは類似度 1、別の人どうしは 0) で、顔の枠は前の人ほど大きい。
/// 見本の形でない識別子は誰も写っていないものとして空を返す
nonisolated func sampleRecapFaces(assetLocalIdentifier: String, peopleSet: SampleRecapPeopleSet) -> [DetectedFace] {
    let parts = assetLocalIdentifier.split(separator: "-")
    guard parts.count == 3, parts[0] == "sample", let month = Int(parts[1]), let index = Int(parts[2]) else { return [] }
    // 1000: 見本の 1 か月の写真の枚数 (いちばん多い見本で 1 万枚ほど) と重ならずに月と番号を 1 つの数にする見当
    let serial = month * 1000 + index
    return peopleSet.photoIntervals.enumerated().compactMap { person, interval in
        guard serial % interval == 0 else { return nil }
        // 0.3・0.02: いちばん前の人の顔が写真の幅の 30% で、後の人ほど 2% ずつ小さい
        let side = 0.3 - Double(person) * 0.02
        return DetectedFace(
            assetLocalIdentifier: assetLocalIdentifier,
            feature: (0..<128).map { $0 == person ? 1 : 0 },
            boundingBox: CGRect(x: 0.1, y: 0.1, width: side, height: side)
        )
    }
}
