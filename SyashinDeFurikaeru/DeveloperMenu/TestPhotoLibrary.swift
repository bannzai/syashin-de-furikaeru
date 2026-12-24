// テスト用の写真を写真ライブラリに足す処理は、写真ライブラリに書き込むため、App Store の審査に出すビルド (Release 構成) に入れない
#if DEBUG
import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import Photos
import UniformTypeIdentifiers

/// 開発者メニューの「テスト用の写真」で写真ライブラリに足す写真の組。組ごとのアルバムにまとめ、アルバムの中の振り返る年の写真の枚数で何枚足したかを数える
nonisolated enum TestPhotoSet: String, CaseIterable, Sendable {
    /// 数の多さを見る組。一覧の読み出しと候補を選ぶ処理が、枚数でどう遅くなるかを測る
    case many
    /// 実機と同じ画素の数の組。1 枚を読む・中身を見る処理が、実機の写真の大きさでどれだけかかるかを測る
    case fullResolution

    /// 写真の幅 (ピクセル)。
    /// 512: 起票の時の見積もりで 1 枚約 32 KB になり、20,000 枚でも約 0.64 GB に収まる大きさ。
    /// 4032: iPhone の 12 MP のカメラの写真の幅
    var pixelWidth: Int {
        switch self {
        case .many: 512
        case .fullResolution: 4032
        }
    }

    /// 写真の高さ (ピクセル)。幅との比は iPhone のカメラの写真と同じ 4:3
    var pixelHeight: Int {
        switch self {
        case .many: 384
        case .fullResolution: 3024
        }
    }

    /// 1 つの年に足す枚数。
    /// 20,000: owner の iPhone の今年の写真の枚数 (issue #75)。
    /// 1,000: 1 つの年の 2 つの組を合わせて issue #75 の上限の 10 GB に収まる枚数。余った Mac の simulator で測った 1 枚の大きさは、原寸の組が 3.46 MB・小さい組が 85 KB (元の JPEG だけ。2026-12-11 に 880 枚と 20,000 枚で測った)。
    /// 写真ライブラリの縮小版とデータベースが 20,880 枚で 2.22 GB 増えた分を足すと、原寸の組を 2,000 枚にした時は合わせて約 11 GB になり上限を超える。
    /// 2 つの年に全部足すと上限を超えるため、別の年に足す前に「テスト用の写真を消す」で消す (全部の年の写真が消える)
    var photoCount: Int {
        switch self {
        case .many: 20_000
        case .fullResolution: 1_000
        }
    }

    /// 足した写真をまとめるアルバムの名前。消す時はこの名前のアルバムの写真だけを消す (利用者の写真を消さないため)
    var albumTitle: String {
        "SyashinDeFurikaeru test photos \(pixelWidth)x\(pixelHeight)"
    }
}

/// テスト用の写真 1 枚の作り方
nonisolated struct TestPhotoPlan: Equatable, Sendable {
    /// 撮影日時として写真ライブラリに書く日時
    let creationDate: Date
    /// 写真ライブラリに書く位置。位置の無い写真は nil
    let location: PhotoCoordinate?
    /// 元にする見本の写真の番号 (samplePhotoURLs() の並びの中の位置)
    let samplePhotoIndex: Int
    /// 見本の写真から切り抜く範囲の左上の位置 (幅に対する割合。0〜0.4)
    let cropX: Double
    /// 見本の写真から切り抜く範囲の左上の位置 (高さに対する割合。0〜0.4)
    let cropY: Double
    /// 写真に重ねる色の色相 (0〜1)
    let tintHue: Double
}

/// 月ごとの写真の枚数の重み (1 月から 12 月)。
/// 旅行の月 (5 月の連休・8 月の夏休み・12 月の年末) を多くし、利用者の写真の月ごとの偏りに似せる。重みの値そのものは実測ではなく、偏りがあることを確かめるための見当
nonisolated let testPhotoMonthWeights = [3, 3, 4, 5, 9, 4, 5, 14, 5, 5, 6, 12]

/// 写真を撮った場所の中心 (緯度, 経度)。家の近く (東京駅) と、旅行の月に行った場所 (5 月は京都駅・8 月は那覇市役所・12 月は札幌駅)。
/// 場所をいくつかに絞るのは、行った場所のページが本物の写真ライブラリと同じく、少ない場所に写真がまとまった時の速さを測るため (場所を毎回ばらばらにすると、場所をまとめる処理が本物では起きない量になる)
nonisolated let testPhotoHome = PhotoCoordinate(latitude: 35.6812, longitude: 139.7671)
/// 旅行の月 (1 から 12) と行った場所の中心
nonisolated let testPhotoTrips: [Int: PhotoCoordinate] = [
    5: PhotoCoordinate(latitude: 34.9858, longitude: 135.7588),
    8: PhotoCoordinate(latitude: 26.2124, longitude: 127.6809),
    12: PhotoCoordinate(latitude: 43.0687, longitude: 141.3508),
]

/// 組の index 番目 (0 から) のテスト用の写真の作り方を返す。photoCount 枚を year 年の 1 月 1 日から now (year 年が終わっていればその年の終わり) までに、testPhotoMonthWeights の割合で、月の初めが now までに来た月だけに分けて置く。
/// 5 枚ごとの後ろの 3 枚は 1 秒おきに撮った続きの写真にし、10 枚のうち 6 枚に位置を付ける。samplePhotoCount は元にする見本の写真の数 (1 以上)。
/// 同じ引数には同じ作り方を返す (足すのを途中で止めて足し直しても、足した写真と同じ並びで続けるため)
nonisolated func testPhotoPlan(index: Int, photoCount: Int, year: Int, now: Date, calendar: Calendar, samplePhotoCount: Int) -> TestPhotoPlan {
    // まだ来ていない月 (月の初めが now より後) の重みは 0 にし、写真を来た月の間だけに分ける (来ていない月の写真は撮った日が now に揃い、日付の分かれ方が本物と違ってしまうため)
    let monthWeights = testPhotoMonthWeights.enumerated().map { monthIndex, weight in
        // 月の初めの日付を作れない時は来た月として扱う (重みを消すと写真を置く月が無くなり得るため。グレゴリオ暦の 1〜12 月では起きない)
        (calendar.date(from: DateComponents(year: year, month: monthIndex + 1)).map { $0 <= now } ?? true) ? weight : 0
    }
    let totalWeight = monthWeights.reduce(0, +)
    // index を、月の重みの合計のうちのどこに当たるかに置き換え、その位置を含む月を選ぶ
    let weightPosition = Double(index) * Double(totalWeight) / Double(max(photoCount, 1))
    // 丸めの誤差で weightPosition が重みの合計に届いた時は、写真を置く最後の月にする (12 月: 呼び出し元は振り返る年 (今の年か前の年) を渡し、1 月は必ず来ているため重みの無い年は来ないが、型の上で月を決めるため)
    let month = (monthWeights.indices.first { weightPosition < Double(monthWeights.prefix($0 + 1).reduce(0, +)) } ?? monthWeights.lastIndex { $0 > 0 } ?? 11) + 1
    // 位置は 10 枚のうち 6 枚に付け、旅行の月はその半分を行った場所にする。中心から約 400 m の内側にずらす (0.004 度)
    let center = testPhotoTrips[month].flatMap { index % 2 == 0 ? $0 : nil } ?? testPhotoHome
    // 7919: 100 と互いに素な素数。続く番号の写真が近くに並ばず、100 枚ごとにしか同じずれに戻らないため
    let jitter = Double((index * 7919) % 100) / 100 * 0.004
    return TestPhotoPlan(
        // 組の中では 0 秒・30 分後・1 時間後から 1 秒おきの 3 枚にする
        creationDate: min(
            testPhotoGroupStart(
                // 1e-9: 割り算の丸めの誤差で、組の境目の番号が前の組に入らないようにする
                indexInMonth: (weightPosition - Double(monthWeights.prefix(month - 1).reduce(0, +))) * Double(photoCount) / Double(totalWeight) + 1e-9,
                photosInMonth: Double(photoCount) * Double(monthWeights[month - 1]) / Double(totalWeight),
                monthStart: calendar.date(from: DateComponents(year: year, month: month)) ?? now,
                monthEnd: min(calendar.date(from: DateComponents(year: year, month: month + 1)) ?? now, now)
            ).addingTimeInterval([0, 1800, 3600, 3601, 3602][index % 5]),
            now
        ),
        location: index % 10 < 6 ? PhotoCoordinate(latitude: center.latitude + jitter, longitude: center.longitude - jitter) : nil,
        samplePhotoIndex: index % max(samplePhotoCount, 1),
        // 5 段・0.1 刻み: 60% の切り抜きが元の絵の中に収まる (0.4 + 0.6 = 1) 範囲で、見本の写真 1 枚から 5 × 5 = 25 通りの違う絵を作るため
        cropX: Double((index / max(samplePhotoCount, 1)) % 5) * 0.1,
        cropY: Double((index / max(samplePhotoCount * 5, 1)) % 5) * 0.1,
        // 37: 360 と互いに素で、続く番号の色相が離れ、360 番ごとにしか同じ色相に戻らないため
        tintHue: Double((index * 37) % 360) / 360
    )
}

/// 月の中の indexInMonth 枚目 (0 から) の写真が入る 5 枚の組の、最初の写真の撮影日時。photosInMonth 枚を 5 枚の組に分け、組を monthStart から monthEnd の 1 時間前までに等しい間隔で並べる
/// (1 時間前までにするのは、組の最後の写真 (組の始めの 1 時間 2 秒後) が monthEnd を越えないため)
nonisolated func testPhotoGroupStart(indexInMonth: Double, photosInMonth: Double, monthStart: Date, monthEnd: Date) -> Date {
    monthStart.addingTimeInterval(
        max(monthEnd.timeIntervalSince(monthStart) - 3600, 0) * min(max((indexInMonth / 5).rounded(.down) * 5 / photosInMonth, 0), 1)
    )
}

/// source から plan の範囲 (幅と高さの 60%) を切り抜いて pixelWidth × pixelHeight に引き伸ばし、plan の色相の色を重ね、細かい粒を足して、JPEG (品質 0.8) にしたデータを返す。作れない時は nil。
/// 粒を足すのは、なめらかな絵だけだと JPEG が本物の写真よりずっと小さくなり、読む・中身を見る時間が本物より短く出るため (起票の時の見積もりも、細かい模様を重ねた絵で測った)
nonisolated func testPhotoJPEGData(source: CGImage, plan: TestPhotoPlan, pixelWidth: Int, pixelHeight: Int) -> Data? {
    guard
        let cropped = source.cropping(
            // 0.6: 切り抜く位置を 5 段ずらしても元の絵の外に出ず (0.4 + 0.6 = 1)、ずらした絵どうしが同じ絵に見えない割合の見当
            to: CGRect(x: Double(source.width) * plan.cropX, y: Double(source.height) * plan.cropY, width: Double(source.width) * 0.6, height: Double(source.height) * 0.6)
        ),
        let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { return nil }
    context.interpolationQuality = .medium
    context.draw(cropped, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
    let tint = hsbToRGB(hue: plan.tintHue)
    context.setBlendMode(.color)
    // 0.25: 元の写真の絵が分かる程度に色を変える濃さ
    context.setFillColor(CGColor(srgbRed: tint.red, green: tint.green, blue: tint.blue, alpha: 0.25))
    context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
    if let pixels = context.data?.bindMemory(to: UInt8.self, capacity: pixelWidth * pixelHeight * 4) {
        // 粒の強さ ±6: 目で見て写真の絵が崩れず、JPEG の大きさが本物の写真に近づく強さの見当
        // 乱数の種は色相から作り、同じ番号の写真は何度作っても同じ粒にする (足し直しても同じ写真になる)。1_000_000: 色相の小数を 6 桁まで種に使う
        var seed = UInt32(truncatingIfNeeded: Int(plan.tintHue * 1_000_000) &+ 1)
        for offset in stride(from: 0, to: pixelWidth * pixelHeight * 4, by: 4) {
            // 1_664_525・1_013_904_223: Numerical Recipes の線形合同法の定数。暗号の強さは要らず、速く同じ並びを作れれば足りるため
            seed = seed &* 1_664_525 &+ 1_013_904_223
            // >> 28: 線形合同法は上の桁ほど偏りが少ないため、上の 4 ビット (0〜15) を使い、8 を引いて -8〜7 にする
            let noise = Int(seed >> 28) - 8
            for channel in 0..<3 {
                pixels[offset + channel] = UInt8(clamping: Int(pixels[offset + channel]) + noise * 6 / 8)
            }
        }
    }
    guard let image = context.makeImage() else { return nil }
    let jpegData = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(jpegData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
    // 0.8: 起票の時の見積もり (Pillow の品質 80) に合わせる
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return jpegData as Data
}

/// 色相 hue (0〜1) の、彩度と明度が最大の色の赤・緑・青 (0〜1)
nonisolated func hsbToRGB(hue: Double) -> (red: Double, green: Double, blue: Double) {
    let scaled = (hue - hue.rounded(.down)) * 6
    let fraction = scaled - scaled.rounded(.down)
    switch Int(scaled) {
    case 0: return (1, fraction, 0)
    case 1: return (1 - fraction, 1, 0)
    case 2: return (0, 1, fraction)
    case 3: return (0, 1 - fraction, 1)
    case 4: return (fraction, 0, 1)
    default: return (1, 0, 1 - fraction)
    }
}

/// 写真ライブラリの、名前が title のアルバム。無い時は nil
nonisolated func testPhotoAlbum(title: String) -> PHAssetCollection? {
    let options = PHFetchOptions()
    options.predicate = NSPredicate(format: "localizedTitle == %@", title)
    return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
}

/// set のアルバムにある、撮影日時が calendar で数えて year 年の写真の枚数 (その年に足した枚数)。アルバムが無い時は 0
nonisolated func testPhotoCount(set: TestPhotoSet, year: Int, calendar: Calendar) -> Int {
    guard let album = testPhotoAlbum(title: set.albumTitle), let options = photoFetchOptions(year: year, calendar: calendar) else { return 0 }
    return PHAsset.fetchAssets(in: album, options: options).count
}

/// テスト用の写真を足せなかった理由
nonisolated enum TestPhotoAddingError: Error {
    /// 元にする見本の写真がアプリに入っていない
    case noSamplePhotos
    /// アルバムを作れなかった
    case albumNotCreated
    /// 写真のデータを作れなかった
    case imageNotEncoded
}

/// set のアルバムの year 年の写真が targetCount 枚 (set.photoCount を超えない) になるまで、テスト用の写真を作って写真ライブラリに足す。
/// 既にアルバムにある year 年の写真の枚数の次の番号から足すため、何度実行しても targetCount 枚より増えない (途中で止めて足し直すと続きから足す)。
/// batchSize 枚ずつ 1 回の変更で足し、足すたびに onProgress へアルバムの year 年の写真の枚数を渡す。1 回の変更を書き込む間に、次の batchSize 枚のデータを作る。取り消されたら次の 1 回の前に CancellationError を投げる。
/// 写真ライブラリへの書き込みの許可が要る。写真は端末の写真ライブラリにだけ書き、どこにも送らない
nonisolated func addTestPhotos(
    set: TestPhotoSet,
    targetCount: Int,
    year: Int,
    now: Date,
    calendar: Calendar,
    batchSize: Int,
    onProgress: @escaping @Sendable (Int) async -> Void
) async throws {
    let sources = samplePhotoURLs().compactMap { url -> CGImage? in
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
    }
    guard !sources.isEmpty else { throw TestPhotoAddingError.noSamplePhotos }
    if testPhotoAlbum(title: set.albumTitle) == nil {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: set.albumTitle)
        }
    }
    guard let album = testPhotoAlbum(title: set.albumTitle) else { throw TestPhotoAddingError.albumNotCreated }
    let indexRange = testPhotoIndexRange(albumCount: testPhotoCount(set: set, year: year, calendar: calendar), targetCount: targetCount, photoCount: set.photoCount)
    var nextIndex = indexRange.lowerBound
    await onProgress(nextIndex)
    let target = indexRange.upperBound
    /// 番号 range の写真の計画とデータを、別のタスクで作り始める
    func encodingTask(range: Range<Int>) -> Task<[(plan: TestPhotoPlan, data: Data)], any Error> {
        Task {
            try range.map { index in
                let plan = testPhotoPlan(index: index, photoCount: set.photoCount, year: year, now: now, calendar: calendar, samplePhotoCount: sources.count)
                guard let data = testPhotoJPEGData(source: sources[plan.samplePhotoIndex], plan: plan, pixelWidth: set.pixelWidth, pixelHeight: set.pixelHeight) else {
                    throw TestPhotoAddingError.imageNotEncoded
                }
                return (plan: plan, data: data)
            }
        }
    }
    var pendingBatch = nextIndex < target ? encodingTask(range: nextIndex..<min(nextIndex + batchSize, target)) : nil
    defer { pendingBatch?.cancel() }
    while let currentBatch = pendingBatch {
        try Task.checkCancellation()
        let batch = try await currentBatch.value
        // 作るのを待つ間に「やめる」が押されても、作るタスクは別のタスクで最後まで進むため、書き込む前にもう一度確かめる
        try Task.checkCancellation()
        nextIndex += batch.count
        pendingBatch = nextIndex < target ? encodingTask(range: nextIndex..<min(nextIndex + batchSize, target)) : nil
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.addAssets(
                batch.compactMap { photo -> PHObjectPlaceholder? in
                    let request = PHAssetCreationRequest.forAsset()
                    request.addResource(with: .photo, data: photo.data, options: nil)
                    request.creationDate = photo.plan.creationDate
                    request.location = photo.plan.location.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
                    return request.placeholderForCreatedAsset
                } as NSArray
            )
        }
        await onProgress(testPhotoCount(set: set, year: year, calendar: calendar))
    }
}

/// アルバムに足す年の写真が albumCount 枚ある組に、targetCount 枚まで足す時の、足す写真の番号の範囲。組の枚数 photoCount を超えては足さず、アルバムが既に目標に届いていれば空の範囲を返す (何度足しても目標より増えないため)
nonisolated func testPhotoIndexRange(albumCount: Int, targetCount: Int, photoCount: Int) -> Range<Int> {
    albumCount..<max(albumCount, min(targetCount, photoCount))
}

/// すべての組のアルバムにある写真と、そのアルバムを写真ライブラリから消す。アルバムが無い時は何もしない (何度実行しても、テスト用の写真以外は消さない)。
/// iOS が消してよいかを利用者に確かめるダイアログを出し、断られた時はエラーを投げる。消した写真は「最近削除した項目」に移る (iOS の決まり)
nonisolated func deleteTestPhotos() async throws {
    let albums = TestPhotoSet.allCases.compactMap { testPhotoAlbum(title: $0.albumTitle) }
    guard !albums.isEmpty else { return }
    let assets = albums.flatMap { album in
        let fetched = PHAsset.fetchAssets(in: album, options: nil)
        return (0..<fetched.count).map { fetched.object(at: $0) }
    }
    try await PHPhotoLibrary.shared().performChanges {
        PHAssetChangeRequest.deleteAssets(assets as NSArray)
        PHAssetCollectionChangeRequest.deleteAssetCollections(albums as NSArray)
    }
}

/// アプリのホームのディレクトリがあるボリュームの空き (バイト)。simulator では、simulator を動かしている Mac のディスクの空きになる。読めない時は nil
nonisolated func availableDiskBytes() -> Int64? {
    (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity).map(Int64.init)
}
#endif
