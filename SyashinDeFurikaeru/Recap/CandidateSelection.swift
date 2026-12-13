import Foundation

/// 写真ライブラリが返す、写真 1 枚の情報。候補を選ぶ時と行った場所を選ぶ時に使う情報だけを持ち、画像そのものは持たない
nonisolated struct LibraryPhoto: Equatable, Sendable {
    /// 写真ライブラリがその写真に付けている識別子 (PHAsset.localIdentifier)
    let localIdentifier: String
    /// 撮影日時
    let creationDate: Date
    /// 利用者がお気に入りの印を付けているか
    let isFavorite: Bool
    /// スクリーンショットか
    let isScreenshot: Bool
    /// 写真に記録された位置。位置情報の無い写真は nil。
    /// 位置を使うのは行った場所のページだけのため、ほかの処理のテストと見本で書かずに済むよう var にして memberwise initializer の既定を nil にしている
    var location: PhotoCoordinate?
    /// 写真を最後に変えた日時 (PHAsset.modificationDate)。写真ライブラリが持っていない時は nil。
    /// 保存した顔の結果が今の写真のものかを見分けるためだけに使い、ほかの処理のテストと見本で書かずに済むよう var にして memberwise initializer の既定を nil にしている
    var modificationDate: Date?
}

/// 写真 1 枚の中身を端末の中で見た結果 (Vision の写りの点と画像の特徴の数値)。候補を選ぶ時にだけ使い、端末に保存せず端末の外へ送らない
nonisolated struct PhotoContentAnalysis: Equatable, Sendable {
    /// 写りの良さの点 (Vision の ImageAestheticsScoresObservation.overallScore。-1〜1 で、大きいほど良い)
    let overallScore: Double
    /// 書類・領収書・メモのような、思い出として撮ったのではない写真か (ImageAestheticsScoresObservation.isUtility)
    let isUtility: Bool
    /// 似ている度合いを比べるための画像の特徴の数値 (Vision の FeaturePrintObservation の要素)。2 枚の近さは featurePrintDistance で求める
    let featurePrint: [Float]
}

/// 2 つの画像の特徴の数値 first と second の近さ (ユークリッド距離。0 は同じ画像)。要素の数が違う時と、どちらかが空 (数値を読めなかった) の時は、比べられないため無限大を返す
nonisolated func featurePrintDistance(first: [Float], second: [Float]) -> Double {
    guard first.count == second.count, !first.isEmpty else { return .infinity }
    return zip(first, second).reduce(0) { $0 + Double($1.0 - $1.1) * Double($1.0 - $1.1) }.squareRoot()
}

/// 月 (1〜12) ごとの写真の枚数 photoCountsByMonth から、12 か月に 1 枚ずつ順に割り当てて (写真の無い月・割り当てきった月は飛ばす) 全体で limit 枚まで割り当てた、月ごとの枚数を返す。
/// どの月の枚数も、その月の写真の枚数を超えない。limit が 0 以下の時は空
nonisolated func monthlyQuotas(photoCountsByMonth: [Int: Int], limit: Int) -> [Int: Int] {
    var quotas = [Int: Int]()
    var remaining = max(limit, 0)
    while remaining > 0, (1...12).contains(where: { quotas[$0, default: 0] < photoCountsByMonth[$0, default: 0] }) {
        for month in 1...12 where remaining > 0 && quotas[month, default: 0] < photoCountsByMonth[month, default: 0] {
            quotas[month, default: 0] += 1
            remaining -= 1
        }
    }
    return quotas
}

/// photos から、候補を選ぶために中身を見る (PhotoContentAnalysis を求める) 写真の識別子を、撮影日時の順に返す。写真の中身は読まず、撮影日時・お気に入りの印・スクリーンショットかどうかだけで選ぶ。
/// 候補になりうる写真 (candidatePool) を、12 か月に 1 枚ずつ順に割り当てて (写真の無い月・割り当てきった月は飛ばす) 全体で tuning.contentScanPhotoLimit 枚まで選ぶ。
/// 月の中では、tuning.prefersFavorites が true ならお気に入りを先に、残りを撮影日時が偏らないよう等間隔に選ぶ。tuning.contentScanPhotoLimit が 0 以下の時は空
nonisolated func contentScanPhotoAssetLocalIdentifiers(photos: [LibraryPhoto], tuning: RecapTuning, year: Int, calendar: Calendar) -> [String] {
    let photosByMonth = Dictionary(grouping: candidatePool(photos: photos, tuning: tuning, year: year, calendar: calendar)) { calendar.component(.month, from: $0.creationDate) }
    let quotas = monthlyQuotas(photoCountsByMonth: photosByMonth.mapValues(\.count), limit: tuning.contentScanPhotoLimit)
    return
        (1...12)
        .flatMap { month in
            favoritesFirstEvenlySpaced(photos: photosByMonth[month] ?? [], count: quotas[month, default: 0], prefersFavorites: tuning.prefersFavorites)
        }
        .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) }
        .map(\.localIdentifier)
}

/// photos から、PCC に渡す候補の識別子を撮影日時の順に返す。analyses は写真の識別子ごとの中身を見た結果 (中身を見ていない写真は入っていない)。
/// 乱数を使わず、photos の並び順にもよらず、同じ入力には同じ出力を返す。
///
/// 返す一覧が満たすこと:
/// - calendar で数えて year 年に撮った写真だけを含む。tuning.excludesScreenshots が true ならスクリーンショットを含まない
/// - tuning.burstMergeIntervalSeconds 秒未満に続けて撮った写真は 1 枚だけを含む (どれを残すかは mergeBursts)
/// - 1 か月から tuning.candidateLimitPerMonth 枚を超えて含まない
/// - 月の中では、まず中身を見た写真から取る。tuning.excludesUtilityPhotos が true なら書類のような写真 (isUtility) を含まず、
///   tuning.prefersFavorites が true ならお気に入りを先に、その中では写りの点 (overallScore) の高い順に取る。ただし、取った写真との特徴の近さ (featurePrintDistance) が
///   tuning.similarPhotoDistance 未満の写真は似た写真として取らない (似た写真のまとまりからは、先に取る 1 枚だけが残る)
/// - 中身を見た写真で月の上限に届かない時は (中身を見られなかった写真が多い月・中身を見た写真が無い月)、中身を見ていない写真から、写真の中身によらず撮影日時が偏らないよう等間隔に足し、
///   tuning.prefersFavorites が true ならお気に入りを先に足す。似た写真・書類のような写真として外した写真では足さない
/// - 全体で tuning.candidateCount 枚を超えない。超える分は、各月の 1 枚目、各月の 2 枚目、… の順に残し (prefersFavorites が true ならお気に入りを先に残す)、順位が同じなら早い月を残す
///
/// 写真が少ない月の空きはほかの月に回さない。1 か月から選ぶのは必ず candidateLimitPerMonth 枚までで、その結果 candidateCount 枚に届かないことがある
/// (特定の月に候補が偏らないことを、枚数を埋めることより優先した。documents/DIRECTION.md「決めたこと」)
nonisolated func selectCandidates(photos: [LibraryPhoto], analyses: [String: PhotoContentAnalysis], tuning: RecapTuning, year: Int, calendar: Calendar) -> [String] {
    let candidateCount = max(tuning.candidateCount, 0)
    let limitPerMonth = max(tuning.candidateLimitPerMonth, 0)
    guard candidateCount > 0, limitPerMonth > 0 else { return [] }

    let photosByMonth = Dictionary(grouping: candidatePool(photos: photos, tuning: tuning, year: year, calendar: calendar)) { calendar.component(.month, from: $0.creationDate) }

    /// 全体の枚数で切る時に先に取る側を小さくする値。prefersFavorites が true の時だけお気に入りを 0 にする
    func favoriteOrder(photo: LibraryPhoto) -> Int {
        tuning.prefersFavorites && photo.isFavorite ? 0 : 1
    }

    // (写真, 月, 月の中の順位)
    var picked: [(photo: LibraryPhoto, month: Int, rank: Int)] = []
    for month in photosByMonth.keys.sorted() {
        let monthPhotos = photosByMonth[month] ?? []
        let distinctPhotos = distinctBestPhotos(
            analyzedPhotos: monthPhotos.compactMap { photo in analyses[photo.localIdentifier].map { (photo: photo, analysis: $0) } }
                .filter { !(tuning.excludesUtilityPhotos && $0.analysis.isUtility) },
            count: limitPerMonth,
            similarPhotoDistance: tuning.similarPhotoDistance,
            favoriteOrder: favoriteOrder
        )
        picked +=
            (distinctPhotos
            + favoritesFirstEvenlySpaced(
                photos: monthPhotos.filter { analyses[$0.localIdentifier] == nil },
                count: limitPerMonth - distinctPhotos.count,
                prefersFavorites: tuning.prefersFavorites
            ))
            .enumerated().map { (photo: $0.element, month: month, rank: $0.offset) }
    }

    return
        picked
        .sorted { (favoriteOrder(photo: $0.photo), $0.rank, $0.month) < (favoriteOrder(photo: $1.photo), $1.rank, $1.month) }
        .prefix(candidateCount)
        .map(\.photo)
        .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) }
        .map(\.localIdentifier)
}

/// photos のうち calendar で数えて year 年に撮った写真 (tuning.excludesScreenshots が true ならスクリーンショットを除く) を撮影日時の順 (同じなら識別子の順) に並べ、
/// tuning.burstMergeIntervalSeconds 秒未満に続けて撮った写真を mergeBursts で 1 枚にまとめた、候補になりうる写真
private nonisolated func candidatePool(photos: [LibraryPhoto], tuning: RecapTuning, year: Int, calendar: Calendar) -> [LibraryPhoto] {
    mergeBursts(
        sortedPhotos:
            photos
            .filter { calendar.component(.year, from: $0.creationDate) == year }
            .filter { !(tuning.excludesScreenshots && $0.isScreenshot) }
            .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) },
        intervalSeconds: tuning.burstMergeIntervalSeconds
    )
}

/// analyzedPhotos (中身を見た写真) から、favoriteOrder の小さい順、写りの点の高い順 (同じなら撮影日時・識別子の順) に、取った写真のどれとも特徴の近さが similarPhotoDistance 以上の写真を count 枚まで取って、取った順に返す
private nonisolated func distinctBestPhotos(
    analyzedPhotos: [(photo: LibraryPhoto, analysis: PhotoContentAnalysis)],
    count: Int,
    similarPhotoDistance: Double,
    favoriteOrder: (LibraryPhoto) -> Int
) -> [LibraryPhoto] {
    var picked: [(photo: LibraryPhoto, analysis: PhotoContentAnalysis)] = []
    for candidate in analyzedPhotos.sorted(by: {
        (favoriteOrder($0.photo), -$0.analysis.overallScore, $0.photo.creationDate, $0.photo.localIdentifier)
            < (favoriteOrder($1.photo), -$1.analysis.overallScore, $1.photo.creationDate, $1.photo.localIdentifier)
    }) where picked.count < count {
        if picked.allSatisfy({ featurePrintDistance(first: $0.analysis.featurePrint, second: candidate.analysis.featurePrint) >= similarPhotoDistance }) {
            picked.append(candidate)
        }
    }
    return picked.map(\.photo)
}

/// photos (撮影日時の順) から count 枚を選ぶ。prefersFavorites が true ならお気に入りを先に (お気に入りの中で等間隔に) 選び、残りをお気に入りでない写真から等間隔に選んで、お気に入り・残りの順に返す。
/// false なら photos 全体から等間隔に選ぶ
private nonisolated func favoritesFirstEvenlySpaced(photos: [LibraryPhoto], count: Int, prefersFavorites: Bool) -> [LibraryPhoto] {
    guard prefersFavorites else { return evenlySpaced(photos: photos, count: count) }
    let favorites = evenlySpaced(photos: photos.filter(\.isFavorite), count: count)
    return favorites + evenlySpaced(photos: photos.filter { !$0.isFavorite }, count: count - favorites.count)
}

/// 撮影日時の順に並んだ sortedPhotos を、まとまりの最初の写真から intervalSeconds 秒未満のものごとに 1 枚にまとめる。
/// まとまりの中にお気に入りがあれば最初のお気に入りを、無ければ最初の写真を残す
private nonisolated func mergeBursts(sortedPhotos: [LibraryPhoto], intervalSeconds: Int) -> [LibraryPhoto] {
    guard intervalSeconds > 0 else { return sortedPhotos }
    var groups: [[LibraryPhoto]] = []
    for photo in sortedPhotos {
        if let start = groups.last?.first, photo.creationDate.timeIntervalSince(start.creationDate) < TimeInterval(intervalSeconds) {
            groups[groups.count - 1].append(photo)
        } else {
            groups.append([photo])
        }
    }
    return groups.map { group in group.first(where: \.isFavorite) ?? group[0] }
}

/// photos から count 枚を、並び順の上で等間隔に選ぶ (各区間の真ん中を取る)。count が photos の数以上なら全部を返す
nonisolated func evenlySpaced(photos: [LibraryPhoto], count: Int) -> [LibraryPhoto] {
    guard count > 0 else { return [] }
    guard photos.count > count else { return photos }
    return (0..<count).map { photos[(2 * $0 + 1) * photos.count / (2 * count)] }
}
