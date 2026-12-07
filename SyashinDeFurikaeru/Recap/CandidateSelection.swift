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
}

/// photos から、PCC に渡す候補の識別子を撮影日時の順に返す。写真の中身は読まず、撮影日時・お気に入りの印・スクリーンショットかどうかだけで選ぶ。
/// 乱数を使わず、photos の並び順にもよらず、同じ入力には同じ出力を返す。
///
/// 返す一覧が満たすこと:
/// - calendar で数えて year 年に撮った写真だけを含む。tuning.excludesScreenshots が true ならスクリーンショットを含まない
/// - tuning.burstMergeIntervalSeconds 秒未満に続けて撮った写真は 1 枚だけを含む (どれを残すかは mergeBursts)
/// - 1 か月から tuning.candidateLimitPerMonth 枚を超えて含まない。月の中では撮影日時が偏らないよう等間隔に選び、tuning.prefersFavorites が true ならお気に入りを先に含める
/// - 全体で tuning.candidateCount 枚を超えない。超える分は、各月の 1 枚目、各月の 2 枚目、… の順に残し (prefersFavorites が true ならお気に入りを先に残す)、順位が同じなら早い月を残す
///
/// 写真が少ない月の空きはほかの月に回さない。1 か月から選ぶのは必ず candidateLimitPerMonth 枚までで、その結果 candidateCount 枚に届かないことがある
/// (特定の月に候補が偏らないことを、枚数を埋めることより優先した。documents/DIRECTION.md「決めたこと」)
nonisolated func selectCandidates(photos: [LibraryPhoto], tuning: RecapTuning, year: Int, calendar: Calendar) -> [String] {
    let candidateCount = max(tuning.candidateCount, 0)
    let limitPerMonth = max(tuning.candidateLimitPerMonth, 0)
    guard candidateCount > 0, limitPerMonth > 0 else { return [] }

    let photosByMonth = Dictionary(
        grouping: mergeBursts(
            sortedPhotos:
                photos
                .filter { calendar.component(.year, from: $0.creationDate) == year }
                .filter { !(tuning.excludesScreenshots && $0.isScreenshot) }
                .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) },
            intervalSeconds: tuning.burstMergeIntervalSeconds
        )
    ) { calendar.component(.month, from: $0.creationDate) }

    /// 全体の枚数で切る時に先に取る側を小さくする値。prefersFavorites が true の時だけお気に入りを 0 にする
    func favoriteOrder(photo: LibraryPhoto) -> Int {
        tuning.prefersFavorites && photo.isFavorite ? 0 : 1
    }

    // (写真, 月, 月の中の順位)
    var picked: [(photo: LibraryPhoto, month: Int, rank: Int)] = []
    for month in photosByMonth.keys.sorted() {
        let monthPhotos = photosByMonth[month] ?? []
        let ordered: [LibraryPhoto]
        if tuning.prefersFavorites {
            let favorites = evenlySpaced(photos: monthPhotos.filter(\.isFavorite), count: limitPerMonth)
            ordered = favorites + evenlySpaced(photos: monthPhotos.filter { !$0.isFavorite }, count: limitPerMonth - favorites.count)
        } else {
            ordered = evenlySpaced(photos: monthPhotos, count: limitPerMonth)
        }
        picked += ordered.enumerated().map { (photo: $0.element, month: month, rank: $0.offset) }
    }

    return
        picked
        .sorted { (favoriteOrder(photo: $0.photo), $0.rank, $0.month) < (favoriteOrder(photo: $1.photo), $1.rank, $1.month) }
        .prefix(candidateCount)
        .map(\.photo)
        .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) }
        .map(\.localIdentifier)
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
private nonisolated func evenlySpaced(photos: [LibraryPhoto], count: Int) -> [LibraryPhoto] {
    guard count > 0 else { return [] }
    guard photos.count > count else { return photos }
    return (0..<count).map { photos[(2 * $0 + 1) * photos.count / (2 * count)] }
}
