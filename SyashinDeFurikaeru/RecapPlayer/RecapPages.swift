import CoreGraphics
import Foundation

/// library から year 年の写真の情報を読み出して返す。写真へのアクセスの許可が無い時 (拒否・未決定) は読み出さずに nil を返す。
/// 最初の画面と開発者メニューの見本の両方がこの関数を通る
nonisolated func loadRecapPhotos(library: some PhotoLibrary, year: Int, calendar: Calendar) async -> [LibraryPhoto]? {
    switch library.access() {
    case .authorized, .limited:
        await library.photos(year: year, calendar: calendar)
    case .denied, .notDetermined:
        nil
    }
}

/// 振り返りのページの並びを返す。ページ 1 (写真の枚数)・ページ 2 (月ごとの枚数) の後に、
/// yearEvaluations の評価のうち photos (写真ライブラリにある year 年の写真) の評価から作ったページ 5 (評価のある月ごとに 1 ページ)・ページ 6 (12 選)・ページ 7 (まとめ)・ページ 8 (共有) を並べる。
/// unavailableReason (PCC を使えなかった理由) がある時は、評価があってもページ 5〜8 の代わりに理由を伝えるページを 1 つ出す (issue #28 の「やること」6)。
/// 評価が 1 枚も無く理由も無い時 (候補にできる写真が無い年) は、ページ 1・2 だけを返す。
/// 1 年のひとことは、今の 12 選について書いたもの (isYearCommentCurrent) の時だけページ 7 に出す。photoImages は写真ライブラリの識別子ごとの、ページに描く写真
nonisolated func recapPages(
    year: Int,
    photos: [LibraryPhoto],
    calendar: Calendar,
    yearEvaluations: YearEvaluations,
    unavailableReason: RecapUnavailableReason?,
    photoImages: [String: CGImage],
    tuning: RecapTuning
) -> [any RecapPage] {
    let monthlyCounts = monthlyPhotoCounts(photos: photos, year: year, calendar: calendar)
    let photoCount = monthlyCounts.reduce(0, +)
    let pages: [any RecapPage] = [
        PhotoCountPage(year: year, photoCount: photoCount),
        MonthlyPhotoCountPage(year: year, monthlyCounts: monthlyCounts),
    ]
    if let unavailableReason {
        return pages + [RecapUnavailablePage(reason: unavailableReason)]
    }
    let libraryAssetLocalIdentifiers = Set(photos.map(\.localIdentifier))
    let evaluations = yearEvaluations.evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) }
    guard !evaluations.isEmpty else { return pages }
    let monthly = monthlyHighlights(evaluations: evaluations, monthlyHighlightCount: tuning.monthlyHighlightCount, calendar: calendar)
    let highlights = libraryYearHighlights(photos: photos, yearEvaluations: yearEvaluations, highlightCount: tuning.highlightCount)
    let highlightIdentifiers = Set(highlights.map(\.assetLocalIdentifier))
    let summaryPage = YearSummaryPage(
        year: year,
        photoCount: photoCount,
        busiestMonth: busiestMonth(monthlyCounts: monthlyCounts),
        highlights: highlights,
        photoImages: photoImages,
        yearComment: isYearCommentCurrent(yearComment: yearEvaluations.yearComment, highlights: highlights) ? yearEvaluations.yearComment?.text : nil
    )
    return pages
        + monthly.enumerated().filter { !$0.element.isEmpty }.map { MonthlyHighlightPage(year: year, month: $0.offset + 1, highlights: $0.element, photoImages: photoImages) }
        + [
            YearHighlightsPage(
                year: year,
                highlights: highlights,
                replacementCandidates: monthly.flatMap { $0 }.filter { !highlightIdentifiers.contains($0.assetLocalIdentifier) },
                photoImages: photoImages
            ),
            summaryPage,
            ShareSummaryPage(summaryPage: summaryPage),
        ]
}

/// recapPages がページに描く写真 (月ごとのハイライトと 12 選) の、写真ライブラリの識別子を返す。
/// yearEvaluations の評価のうち photos にある写真の評価だけから作る (recapPages と同じ)。
/// unavailableReason (PCC を使えなかった理由) がある時は、recapPages が写真を描くページを出さないため空を返す
nonisolated func recapPhotoAssetLocalIdentifiers(
    photos: [LibraryPhoto],
    calendar: Calendar,
    yearEvaluations: YearEvaluations,
    unavailableReason: RecapUnavailableReason?,
    tuning: RecapTuning
) -> Set<String> {
    guard unavailableReason == nil else { return [] }
    let libraryAssetLocalIdentifiers = Set(photos.map(\.localIdentifier))
    return Set(
        (monthlyHighlights(
            evaluations: yearEvaluations.evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) },
            monthlyHighlightCount: tuning.monthlyHighlightCount, calendar: calendar
        ).flatMap { $0 }
            + libraryYearHighlights(photos: photos, yearEvaluations: yearEvaluations, highlightCount: tuning.highlightCount))
            .map(\.assetLocalIdentifier)
    )
}

/// ページに描く写真 (recapPhotoAssetLocalIdentifiers) のうち excluding に無いものを loadImage で長辺 recapPagePhotoLongEdgePixels ピクセルに読み、識別子ごとに返す。読めなかった写真は入れない。
/// unavailableReason (PCC を使えなかった理由) がある時は、ページに描く写真が無いため loadImage を呼ばない (理由のページを出す前に、出さない写真を読んで待たせないため)
nonisolated func loadRecapPhotoImages(
    photos: [LibraryPhoto],
    calendar: Calendar,
    yearEvaluations: YearEvaluations,
    unavailableReason: RecapUnavailableReason?,
    tuning: RecapTuning,
    excluding: Set<String>,
    loadImage: @Sendable (String, Int) async throws -> CGImage
) async -> [String: CGImage] {
    var photoImages: [String: CGImage] = [:]
    for assetLocalIdentifier in recapPhotoAssetLocalIdentifiers(
        photos: photos,
        calendar: calendar,
        yearEvaluations: yearEvaluations,
        unavailableReason: unavailableReason,
        tuning: tuning
    ).subtracting(excluding) {
        photoImages[assetLocalIdentifier] = try? await loadImage(assetLocalIdentifier, recapPagePhotoLongEdgePixels)
    }
    return photoImages
}

/// 開発者メニューの見本の月ごとの写真の枚数 (1 月から 12 月の順)。いちばん多い月 (8 月) が 1 つに決まり、少ない月と多い月の差が棒で見分けられる枚数にした
nonisolated let sampleRecapMonthlyPhotoCounts = [86, 64, 152, 210, 98, 77, 143, 265, 120, 91, 58, 134]

/// 開発者メニューの見本の写真ライブラリの、既定の 1 年の写真の枚数 (開発者メニューで枚数を変えていない時の見本)。月ごとの見本の枚数の合計
nonisolated let sampleRecapDefaultPhotoCount = sampleRecapMonthlyPhotoCounts.reduce(0, +)

/// 開発者メニューの見本の写真ライブラリ。year 年に photoCount 枚の写真があるものとして返す。
/// 月ごとの枚数は sampleMonthlyPhotoCounts(photoCount:) で割り振る
nonisolated struct SampleRecapPhotoLibrary: PhotoLibrary {
    /// 1 年の写真の枚数。既定は sampleRecapDefaultPhotoCount (開発者メニューで枚数を変えていない時の見本)
    var photoCount = sampleRecapDefaultPhotoCount

    /// 見本はいつでも読めるものとして扱う
    func access() -> PhotoLibraryAccess {
        .authorized
    }

    /// year 年の月ごとに sampleMonthlyPhotoCounts(photoCount:) の枚数の写真を返す。識別子は「sample-<月>-<月の中の番号 (0 から)>」。
    /// 月の写真は、月の初めから 28 日の間に等しい間隔で並べる (28: どの月にもある日の数。枚数が多くても撮影日時がその月から出ないようにするため)
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto] {
        sampleMonthlyPhotoCounts(photoCount: photoCount).enumerated().flatMap { monthIndex, count in
            calendar.date(from: DateComponents(year: year, month: monthIndex + 1, day: 1)).map { monthStart in
                (0..<count).map { photoIndex in
                    LibraryPhoto(
                        localIdentifier: "sample-\(monthIndex + 1)-\(photoIndex)",
                        creationDate: monthStart.addingTimeInterval(Double(photoIndex) * 28 * 24 * 60 * 60 / Double(count)),
                        isFavorite: false,
                        isScreenshot: false
                    )
                }
            } ?? []
        }
    }
}

/// 1 年の写真の枚数 photoCount (0 未満は 0) を、sampleRecapMonthlyPhotoCounts の比で 12 か月に割り振った枚数 (1 月から 12 月の順。合計は photoCount)。
/// 割り切れずに余る枚数は、割った余りの大きい月から 1 枚ずつ足す (余りが同じなら早い月から)
nonisolated func sampleMonthlyPhotoCounts(photoCount: Int) -> [Int] {
    let total = max(photoCount, 0)
    let weightTotal = sampleRecapDefaultPhotoCount
    let floors = sampleRecapMonthlyPhotoCounts.map { total * $0 / weightTotal }
    return floors.indices.map { month in
        floors[month]
            + (sampleRecapMonthlyPhotoCounts.indices
                .sorted { (-(total * sampleRecapMonthlyPhotoCounts[$0] % weightTotal), $0) < (-(total * sampleRecapMonthlyPhotoCounts[$1] % weightTotal), $1) }
                .prefix(total - floors.reduce(0, +))
                .contains(month) ? 1 : 0)
    }
}
