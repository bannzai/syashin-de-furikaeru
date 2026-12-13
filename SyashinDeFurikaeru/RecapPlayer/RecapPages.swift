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

/// 振り返りのページの並びを返す。ページ 1 (写真の枚数)・ページ 2 (月ごとの枚数)・ページ 3 (行った場所。places が空の時は出さない)・ページ 4 (一緒に写った人。people が空で keepsPeoplePage が false の時は出さない) の後に、
/// yearEvaluations の評価のうち photos (写真ライブラリにある year 年の写真) の評価から作ったページ 5 (評価のある月ごとに 1 ページ)・ページ 6 (12 選)・ページ 7 (まとめ)・ページ 8 (共有) を並べる。
/// unavailableReason (PCC を使えなかった理由) がある時は、評価があってもページ 5〜8 の代わりに理由を伝えるページを 1 つ出す (issue #28 の「やること」6)。
/// 評価が 1 枚も無く理由も無い時 (候補にできる写真が無い年) は、ページ 1〜4 だけを返す。ページ 3・4 は PCC を使わないため、理由がある時も出す。
/// 1 年のひとことは、今の 12 選について書いたもの (isYearCommentCurrent) の時だけページ 7 に出す。photoImages は写真ライブラリの識別子ごとの、ページに描く写真。
/// places は地名を付けた行った場所 (loadRecapPlaces)、placesMap はその場所を塗った地図 (loadRecapPlacesMap。陸地の形を読めない時は nil で、行った場所のページを地図なしで出す)。people は写真の多い順の一緒に写った人 (loadRecapPeople) で、顔を調べている間は途中の結果、まだ 1 人も決まっていない間は nil (人のページは探していることを書く)。
/// keepsPeoplePage は、people が空でも人のページを出すか (顔を調べ終える前に開いた振り返りは、開いた後にページの数を変えないため true にする。RecapPlayerView)
nonisolated func recapPages(
    year: Int,
    photos: [LibraryPhoto],
    calendar: Calendar,
    yearEvaluations: YearEvaluations,
    unavailableReason: RecapUnavailableReason?,
    photoImages: [String: CGImage],
    places: [RecapPlace],
    placesMap: RecapPlacesMap?,
    people: [RecapPerson]?,
    keepsPeoplePage: Bool,
    tuning: RecapTuning
) -> [any RecapPage] {
    let monthlyCounts = monthlyPhotoCounts(photos: photos, year: year, calendar: calendar)
    let photoCount = monthlyCounts.reduce(0, +)
    let pages: [any RecapPage] =
        [
            PhotoCountPage(year: year, photoCount: photoCount),
            MonthlyPhotoCountPage(year: year, monthlyCounts: monthlyCounts),
        ] + (places.isEmpty ? [] : [PlacesPage(places: places, map: placesMap)]) + (people?.isEmpty == true && !keepsPeoplePage ? [] : [PeoplePage(people: people)])
    if let unavailableReason {
        return pages + [RecapUnavailablePage(reason: unavailableReason)]
    }
    let libraryAssetLocalIdentifiers = Set(photos.map(\.localIdentifier))
    let evaluations = yearEvaluations.evaluations.filter { libraryAssetLocalIdentifiers.contains($0.assetLocalIdentifier) }
    guard !evaluations.isEmpty else { return pages }
    let monthly = monthlyHighlights(evaluations: evaluations, monthlyHighlightCount: tuning.monthlyHighlightCount, calendar: calendar)
    let highlights = libraryYearHighlights(photos: photos, yearEvaluations: yearEvaluations, highlightCount: tuning.highlightCount)
    return pages
        + monthly.enumerated().filter { !$0.element.isEmpty }.map { MonthlyHighlightPage(year: year, month: $0.offset + 1, highlights: $0.element, photoImages: photoImages) }
        + [
            YearHighlightsPage(
                year: year,
                highlights: highlights,
                // evaluations.count: 枚数で切らず、その月の評価済みの写真をすべて選び直しに並べる (issue #88 の「その月の評価済みの写真」)
                monthlyEvaluations: monthlyHighlights(evaluations: evaluations, monthlyHighlightCount: evaluations.count, calendar: calendar),
                calendar: calendar,
                photoImages: photoImages
            ),
            YearSummaryPage(
                year: year,
                photoCount: photoCount,
                busiestMonth: busiestMonth(monthlyCounts: monthlyCounts),
                highlights: highlights,
                photoImages: photoImages,
                yearComment: isYearCommentCurrent(yearComment: yearEvaluations.yearComment, highlights: highlights) ? yearEvaluations.yearComment?.text : nil
            ),
            ShareSummaryPage(year: year, photoCount: photoCount, monthlyCounts: monthlyCounts, placeCount: recapPlaceCount(places: places), highlights: highlights, photoImages: photoImages),
        ]
}

/// recapPages がページに描く写真 (月ごとのハイライトと 12 選) の、写真ライブラリの識別子を返す。
/// 12 選の選び直しの画面にだけ出る写真 (月ごとのハイライトに入らない評価済みの写真) は含めない (選び直しの画面を開いた時に、その画面が読む)。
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
/// 同時に読むのは tuning.concurrentScanCount 枚まで。
/// unavailableReason (PCC を使えなかった理由) がある時は、ページに描く写真が無いため loadImage を呼ばない (理由のページを出す前に、出さない写真を読んで待たせないため)
/// @concurrent: 写真の縮小は重い同期の処理で、呼んだ側 (振り返りを開く画面、MainActor) で動くと待つ間の画面の動きが止まるため、呼んだ側の外で動かす (issue #67)
@concurrent nonisolated func loadRecapPhotoImages(
    photos: [LibraryPhoto],
    calendar: Calendar,
    yearEvaluations: YearEvaluations,
    unavailableReason: RecapUnavailableReason?,
    tuning: RecapTuning,
    excluding: Set<String>,
    loadImage: @escaping @Sendable (String, Int) async throws -> CGImage
) async -> [String: CGImage] {
    Dictionary(
        await concurrentlyMapped(
            inputs: Array(
                recapPhotoAssetLocalIdentifiers(
                    photos: photos,
                    calendar: calendar,
                    yearEvaluations: yearEvaluations,
                    unavailableReason: unavailableReason,
                    tuning: tuning
                )
                .subtracting(excluding)
            ),
            concurrentCount: tuning.concurrentScanCount
        ) { assetLocalIdentifier in
            (try? await loadImage(assetLocalIdentifier, recapPagePhotoLongEdgePixels)).map { (assetLocalIdentifier, $0) }
        }
        .compactMap { $0 }
    ) { first, _ in first }
}

/// 12 選の選び直しの画面に出す、ページに無い写真 assetLocalIdentifier を loadImage で長辺 recapPagePhotoLongEdgePixels ピクセルに読んで返す。読めなかった時は nil を返す。
/// @concurrent: 写真の縮小は重い同期の処理で、呼んだ側 (選び直しの画面、MainActor) で動くと読む間の格子のスクロールと操作が止まるため、呼んだ側の外で動かす
@concurrent nonisolated func loadRecapSwapChoiceImage(
    assetLocalIdentifier: String,
    loadImage: @Sendable (String, Int) async throws -> CGImage
) async -> CGImage? {
    try? await loadImage(assetLocalIdentifier, recapPagePhotoLongEdgePixels)
}

/// 開発者メニューの見本の月ごとの写真の枚数 (1 月から 12 月の順)。いちばん多い月 (8 月) が 1 つに決まり、少ない月と多い月の差がタイルの明るさと棒の高さで見分けられる枚数にした
nonisolated let sampleRecapMonthlyPhotoCounts = [86, 64, 152, 210, 98, 77, 143, 265, 120, 91, 58, 134]

/// 開発者メニューの見本の写真ライブラリの、既定の 1 年の写真の枚数 (開発者メニューで枚数を変えていない時の見本)。月ごとの見本の枚数の合計
nonisolated let sampleRecapDefaultPhotoCount = sampleRecapMonthlyPhotoCounts.reduce(0, +)

/// 開発者メニューの見本の写真に付ける位置の組。見本の写真ライブラリと、通信しない見本の地名 (sampleRecapPlaceName) が使う
nonisolated enum SampleRecapPlaceSet: String, CaseIterable, Sendable {
    /// モックの「03 行った場所」の 6 か所 (8 月だけ 2 か所)。海外 (台北市) を含む
    case mock
    /// 1 つの街 (鎌倉市) だけに 3 つの月で行った年
    case singleCity
    /// 国内の 6 か所 (北海道から九州まで)
    case domestic
    /// 月ごとに 2 か所の 24 か所 (調整する値の既定で出せるいちばん多い数)。長い地名を含む (いちばん多い時と長い地名でもページからはみ出さないかを確かめるため)
    case maximum
    /// 6 つの地域 (日本・アメリカの西海岸・イギリス・南アメリカ・アフリカ・オーストラリア) の 6 か所。
    /// 大きい枠と小さい枠 (1 + 3) より地域が多い時に、残りの地域を最後の小さい枠にまとめて全部の場所を塗るかを確かめるため
    case worldwide
    /// 位置情報の無い写真だけ (行った場所のページが出ない時を確かめるため)
    case noLocation

    /// 組に入る場所 (撮った月・見本の地名)。同じ月の場所どうしは、同じ場所とみなす距離 (RecapTuning.samePlaceDistanceKilometers) の既定より離してある
    private var monthAndNames: [(month: Int, name: String)] {
        switch self {
        case .mock:
            [
                (1, "鎌倉市"),
                (3, "金沢市"),
                (5, "札幌市"),
                (8, "台北市"),
                (8, "那覇市"),
                (11, "京都市"),
            ]
        case .singleCity:
            [
                (1, "鎌倉市"),
                (5, "鎌倉市"),
                (10, "鎌倉市"),
            ]
        case .domestic:
            [
                (2, "札幌市"),
                (4, "京都市"),
                (4, "大阪市"),
                (7, "鎌倉市"),
                (9, "金沢市"),
                (12, "福岡市"),
            ]
        case .maximum:
            [
                (1, "南アルプス市"),
                (1, "鎌倉市"),
                (2, "札幌市"),
                (2, "小樽市"),
                (3, "金沢市"),
                (3, "富山市"),
                (4, "京都市"),
                (4, "大阪市"),
                (5, "福岡市"),
                (5, "長崎市"),
                (6, "仙台市"),
                (6, "盛岡市"),
                (7, "那覇市"),
                (7, "石垣市"),
                (8, "台北市"),
                (8, "高雄市"),
                (9, "Rancho Palos Verdes"),
                (9, "Los Angeles"),
                (10, "広島市"),
                (10, "松山市"),
                (11, "名古屋市"),
                (11, "静岡市"),
                (12, "函館市"),
                (12, "Llanfairpwllgwyngyll"),
            ]
        case .worldwide:
            [
                (1, "鎌倉市"),
                (3, "Los Angeles"),
                (5, "Llanfairpwllgwyngyll"),
                (7, "Rio de Janeiro"),
                (9, "Cape Town"),
                (11, "Sydney"),
            ]
        case .noLocation:
            []
        }
    }

    /// 組に入る場所 (撮った月・見本の写真に付ける座標・見本の地名)。座標は sampleRecapPlaceCoordinates から引く
    var places: [(month: Int, coordinate: PhotoCoordinate, name: String)] {
        monthAndNames.compactMap { month, name in
            sampleRecapPlaceCoordinates[name].map { (month, $0, name) }
        }
    }
}

/// 見本の地名ごとの、見本の写真に付ける座標 (その街の中心のあたり)
private nonisolated let sampleRecapPlaceCoordinates: [String: PhotoCoordinate] = [
    "鎌倉市": PhotoCoordinate(latitude: 35.319, longitude: 139.547),
    "金沢市": PhotoCoordinate(latitude: 36.561, longitude: 136.656),
    "札幌市": PhotoCoordinate(latitude: 43.062, longitude: 141.354),
    "台北市": PhotoCoordinate(latitude: 25.033, longitude: 121.565),
    "那覇市": PhotoCoordinate(latitude: 26.212, longitude: 127.681),
    "京都市": PhotoCoordinate(latitude: 35.012, longitude: 135.768),
    "南アルプス市": PhotoCoordinate(latitude: 35.608, longitude: 138.465),
    "小樽市": PhotoCoordinate(latitude: 43.190, longitude: 140.994),
    "富山市": PhotoCoordinate(latitude: 36.695, longitude: 137.211),
    "大阪市": PhotoCoordinate(latitude: 34.694, longitude: 135.502),
    "福岡市": PhotoCoordinate(latitude: 33.590, longitude: 130.402),
    "長崎市": PhotoCoordinate(latitude: 32.750, longitude: 129.878),
    "仙台市": PhotoCoordinate(latitude: 38.268, longitude: 140.869),
    "盛岡市": PhotoCoordinate(latitude: 39.702, longitude: 141.154),
    "石垣市": PhotoCoordinate(latitude: 24.340, longitude: 124.156),
    "高雄市": PhotoCoordinate(latitude: 22.627, longitude: 120.301),
    "Rancho Palos Verdes": PhotoCoordinate(latitude: 33.744, longitude: -118.387),
    "Los Angeles": PhotoCoordinate(latitude: 34.052, longitude: -118.244),
    "広島市": PhotoCoordinate(latitude: 34.385, longitude: 132.455),
    "松山市": PhotoCoordinate(latitude: 33.839, longitude: 132.766),
    "名古屋市": PhotoCoordinate(latitude: 35.181, longitude: 136.906),
    "静岡市": PhotoCoordinate(latitude: 34.975, longitude: 138.383),
    "函館市": PhotoCoordinate(latitude: 41.769, longitude: 140.729),
    "Llanfairpwllgwyngyll": PhotoCoordinate(latitude: 53.221, longitude: -4.209),
    "Rio de Janeiro": PhotoCoordinate(latitude: -22.907, longitude: -43.173),
    "Cape Town": PhotoCoordinate(latitude: -33.925, longitude: 18.424),
    "Sydney": PhotoCoordinate(latitude: -33.869, longitude: 151.209),
]

/// placeSet の場所のうち、座標を coordinate と同じ桁に丸めると coordinate になる場所の見本の地名。当たる場所が無い時は nil (通信できない・地名が返らない時と同じ)
nonisolated func sampleRecapPlaceName(coordinate: RoundedCoordinate, placeSet: SampleRecapPlaceSet) -> String? {
    placeSet.places.first { RoundedCoordinate(coordinate: $0.coordinate, decimalDigits: coordinate.decimalDigits) == coordinate }?.name
}

/// 開発者メニューの見本の写真ライブラリ。year 年に photoCount 枚の写真があるものとして返す。
/// 月ごとの枚数は sampleMonthlyPhotoCounts(photoCount:) で割り振る。位置は placeSet の同じ月の場所を、月の中の番号の順に繰り返して付ける (その月の場所が無い時は位置情報の無い写真)
nonisolated struct SampleRecapPhotoLibrary: PhotoLibrary {
    /// 1 年の写真の枚数。既定は sampleRecapDefaultPhotoCount (開発者メニューで枚数を変えていない時の見本)
    var photoCount = sampleRecapDefaultPhotoCount
    /// 写真に付ける位置の組。既定はモックの 6 か所 (開発者メニューで組を変えていない時の見本)
    var placeSet = SampleRecapPlaceSet.mock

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
                    let monthPlaces = placeSet.places.filter { $0.month == monthIndex + 1 }
                    return LibraryPhoto(
                        localIdentifier: "sample-\(monthIndex + 1)-\(photoIndex)",
                        creationDate: monthStart.addingTimeInterval(Double(photoIndex) * 28 * 24 * 60 * 60 / Double(count)),
                        isFavorite: false,
                        isScreenshot: false,
                        location: monthPlaces.isEmpty ? nil : monthPlaces[photoIndex % monthPlaces.count].coordinate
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
