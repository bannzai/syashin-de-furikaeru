import CoreLocation
import Foundation
import MapKit

/// 写真に記録された位置 (緯度と経度。単位は度)。写真ライブラリが返す値のままで、丸めていない
nonisolated struct PhotoCoordinate: Equatable, Hashable, Sendable {
    /// 緯度 (度)
    let latitude: Double
    /// 経度 (度)
    let longitude: Double
}

/// 地名に変えるために端末の外 (Apple の地図のサービス) へ送る、小数点以下の決めた桁に丸めた座標。
/// 丸める初期化 (init(coordinate:decimalDigits:)) でしか作れないため、この型を受け取る処理には丸めていない座標を渡せない。
/// 同じ座標かどうかは、丸めた値を 10 の桁数乗した整数で比べる (小数の誤差で同じ座標を別のものと見ないため)
nonisolated struct RoundedCoordinate: Hashable, Sendable {
    /// 緯度に 10 の decimalDigits 乗を掛けて丸めた整数
    private let latitudeUnits: Int
    /// 経度に 10 の decimalDigits 乗を掛けて丸めた整数
    private let longitudeUnits: Int
    /// 丸めた桁 (小数点以下)
    let decimalDigits: Int

    /// 座標を丸めて送れる桁の上限。2 (約 1 km): 写真の許可を求める文言・最初の画面・プライバシーポリシーが、Apple の地図のサービスへ送る座標を約 1 km に丸めると約束しているため。
    /// 開発者メニューを入れた TestFlight のビルドで桁を変えても、これより細かい座標は送らない
    static let maximumDecimalDigits = 2

    /// coordinate の緯度と経度を、それぞれ小数点以下 decimalDigits 桁に丸める (いちばん近い値へ。ちょうど中間は 0 から遠い側)。
    /// decimalDigits は 0 から maximumDecimalDigits の間に収める (0 未満は 0、上限を超えると上限)
    init(coordinate: PhotoCoordinate, decimalDigits: Int) {
        let digits = min(max(decimalDigits, 0), Self.maximumDecimalDigits)
        let scale = pow(10, Double(digits))
        self.latitudeUnits = Int((coordinate.latitude * scale).rounded())
        self.longitudeUnits = Int((coordinate.longitude * scale).rounded())
        self.decimalDigits = digits
    }

    /// 丸めた緯度 (度)
    var latitude: Double {
        Double(latitudeUnits) / pow(10, Double(decimalDigits))
    }

    /// 丸めた経度 (度)
    var longitude: Double {
        Double(longitudeUnits) / pow(10, Double(decimalDigits))
    }
}

/// 1 か月の中で近い写真をまとめた場所 (地名を付ける前)
nonisolated struct MonthlyPlace: Equatable, Sendable {
    /// 撮った月 (1〜12)
    let month: Int
    /// 場所の代表の座標。まとめた写真のうち最初に撮った写真の座標
    let coordinate: PhotoCoordinate
    /// まとめた写真の枚数
    let photoCount: Int
}

/// 振り返りのページ 3 に出す、地名を付けた場所の 1 行
nonisolated struct RecapPlace: Equatable, Sendable {
    /// 撮った月 (1〜12)
    let month: Int
    /// 地名 (市区町村の細かさ)
    let name: String
}

/// 地球の半径 (km)。6371: 地球を球とみなした時の平均の半径で、同じ場所とみなす距離 (RecapTuning.samePlaceDistanceKilometers) を比べるには十分な細かさ
nonisolated let earthRadiusKilometers = 6371.0

/// origin と destination の間の、地球を球とみなした時の地表の距離 (km。haversine の式)
nonisolated func distanceKilometers(origin: PhotoCoordinate, destination: PhotoCoordinate) -> Double {
    let radiansPerDegree = Double.pi / 180
    return 2 * earthRadiusKilometers
        * asin(
            min(
                sqrt(
                    pow(sin((destination.latitude - origin.latitude) * radiansPerDegree / 2), 2)
                        + cos(origin.latitude * radiansPerDegree) * cos(destination.latitude * radiansPerDegree) * pow(sin((destination.longitude - origin.longitude) * radiansPerDegree / 2), 2)
                ),
                1
            )
        )
}

/// photos のうち calendar で数えて year 年に撮った位置情報のある写真を、月ごとに近いもの同士でまとめ、月ごとに写真の多い場所から placesPerMonth 個まで返す。
/// 端末の中だけで計算し、写真の中身を読まない (撮影日時と位置情報だけを使う)。
///
/// 返す一覧が満たすこと:
/// - 位置情報の無い写真とスクリーンショットを数えない (スクリーンショットは撮った写真ではないため。ページ 1・2 の枚数と同じ扱い)
/// - 同じ月の写真は、撮った順に見て、それより前にできた場所の代表の座標から samePlaceDistanceKilometers km 以内なら最初に当たった場所にまとめ、どこにも当たらなければ新しい場所にする。
///   場所の代表の座標は、その場所に最初にまとめた写真の座標 (撮った日時が同じ写真は識別子の順に見るため、photos の並び順によらず同じ結果になる)
/// - 月の順 (1 月から)。同じ月の中は写真の多い順で、枚数が同じなら先に撮った写真で始まった場所が先
/// - placesPerMonth が 0 以下の時と、位置情報のある写真が無い時は空
/// - 12 か月より多い月を持つ暦の 13 番目以降の月の写真は数えない (振り返りの画面は recapCalendar を渡す)
nonisolated func monthlyPlaces(photos: [LibraryPhoto], year: Int, calendar: Calendar, placesPerMonth: Int, samePlaceDistanceKilometers: Double) -> [MonthlyPlace] {
    guard placesPerMonth > 0 else { return [] }
    let photosByMonth = Dictionary(
        grouping:
            photos
            .filter { !$0.isScreenshot && $0.location != nil && calendar.component(.year, from: $0.creationDate) == year }
            .sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) }
    ) { calendar.component(.month, from: $0.creationDate) }
    return (1...12).flatMap { month in
        var places: [(coordinate: PhotoCoordinate, photoCount: Int)] = []
        for photo in photosByMonth[month] ?? [] {
            guard let location = photo.location else { continue }
            if let index = places.firstIndex(where: { distanceKilometers(origin: $0.coordinate, destination: location) <= samePlaceDistanceKilometers }) {
                places[index].photoCount += 1
            } else {
                places.append((coordinate: location, photoCount: 1))
            }
        }
        // places は始まった順 (先に撮った写真で始まった場所が先) に並んでいるため、枚数が同じ時は元の位置で比べる
        return places.enumerated()
            .sorted { ($1.element.photoCount, $0.offset) < ($0.element.photoCount, $1.offset) }
            .prefix(placesPerMonth)
            .map { MonthlyPlace(month: month, coordinate: $0.element.coordinate, photoCount: $0.element.photoCount) }
    }
}

/// monthlyPlaces の場所の座標を小数点以下 coordinateDecimalDigits 桁に丸めて placeName に渡し、地名を付けた行を monthlyPlaces の順に返す。
/// placeName に渡すのは丸めた座標だけで、同じ丸めた座標は (月をまたいでも) 1 回だけ渡す (documents/DIRECTION.md「決めたこと」2026-12-06)。
/// placeName が nil か空の地名を返した場所 (通信できない・地名が無い) は出さずに残りを返す。同じ月に同じ地名が 2 つ以上あれば、先の 1 つだけを返す
/// (近くの 2 つの場所が同じ市区町村になった時に、同じ地名を同じ月に並べないため)。
/// 呼んだタスクが取り消された後は、まだ問い合わせていない座標を placeName に渡さず、それまでに付けた行を返す (振り返りを開かずに終える時に、地図のサービスへの問い合わせを続けないため)
nonisolated func namedRecapPlaces(
    monthlyPlaces: [MonthlyPlace],
    coordinateDecimalDigits: Int,
    placeName: @Sendable (RoundedCoordinate) async -> String?
) async -> [RecapPlace] {
    var names: [RoundedCoordinate: String?] = [:]
    var result: [RecapPlace] = []
    for place in monthlyPlaces {
        let rounded = RoundedCoordinate(coordinate: place.coordinate, decimalDigits: coordinateDecimalDigits)
        let name: String?
        if let known = names[rounded] {
            name = known
        } else {
            guard !Task.isCancelled else { break }
            name = await placeName(rounded)
            names[rounded] = .some(name)
        }
        guard let name, !name.isEmpty, !result.contains(RecapPlace(month: place.month, name: name)) else { continue }
        result.append(RecapPlace(month: place.month, name: name))
    }
    return result
}

/// photos から year 年の月ごとの代表の場所を tuning の値 (月ごとに出す場所の数・同じ場所とみなす距離・座標を丸める桁) で選び、placeName で地名を付けて返す。
/// 位置情報のある写真が無い時は placeName を呼ばずに空を返す
nonisolated func loadRecapPlaces(
    photos: [LibraryPhoto],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    placeName: @Sendable (RoundedCoordinate) async -> String?
) async -> [RecapPlace] {
    await namedRecapPlaces(
        monthlyPlaces: monthlyPlaces(
            photos: photos,
            year: year,
            calendar: calendar,
            placesPerMonth: tuning.placesPerMonth,
            samePlaceDistanceKilometers: tuning.samePlaceDistanceKilometers
        ),
        coordinateDecimalDigits: tuning.coordinateDecimalDigits,
        placeName: placeName
    )
}

/// アプリが動いている間に求めた、丸めた座標ごとの地名。端末には保存せず、アプリを終えると消える。
/// 振り返りを開き直すたびに同じ座標を地図のサービスへ問い合わせ直さないために置く (地図のサービスはアプリごとに問い合わせの回数を制限する。docs/PrivacyPolicy-ja.md が引く Apple の文書)。
/// 複数の振り返りの開き方から同時に使うため actor にする
actor PlaceNameMemory {
    /// 求められた地名。nil (求められなかった) は覚えない
    private var names: [RoundedCoordinate: String] = [:]

    /// coordinate の地名を、覚えていればそれを返し、覚えていなければ lookup で求めて返す。
    /// 求められた地名だけを覚え、nil か空の地名は覚えない (通信できなかった座標を、次に開く時に問い合わせ直すため)
    func name(coordinate: RoundedCoordinate, lookup: @Sendable (RoundedCoordinate) async -> String?) async -> String? {
        if let known = names[coordinate] {
            return known
        }
        guard let name = await lookup(coordinate), !name.isEmpty else { return nil }
        names[coordinate] = name
        return name
    }
}

/// 丸めた座標 coordinate の市区町村の名前を、Apple の地図のサービス (MapKit の MKReverseGeocodingRequest) に聞いて返す。
/// 返す地名の言語は MKReverseGeocodingRequest.preferredLocale を設定せず地図のサービスに任せている。SDK のヘッダーは、設定しない時にどの言語で返るかを書いておらず、未確認 (実機で確かめる。issue #2)。
/// 通信できない・地名が返らない時は nil。返すのは市区町村の名前 (MKAddressRepresentations.cityName) だけで、番地や建物の名前 (MKMapItem.name) に代えない
@MainActor func cityNameWithAppleMaps(coordinate: RoundedCoordinate) async -> String? {
    guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) else {
        return nil
    }
    return try? await request.mapItems.first?.addressRepresentations?.cityName
}
