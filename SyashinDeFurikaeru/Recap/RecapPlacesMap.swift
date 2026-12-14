import CoreGraphics
import Foundation
import SwiftUI

/// 地図に描く陸地の 1 つの輪 (陸地の外周か、陸地の中の穴)。アプリに同梱した Natural Earth の陸地の形から読む (出どころは assets/CREDITS.md「地図の陸地の形」)
nonisolated struct LandRing: Equatable, Sendable {
    /// 輪の点。x が経度、y が緯度 (度)
    let points: [CGPoint]
    /// points を囲む四角。x が経度、y が緯度 (度)。枠に入るかを、点を全部見ずに決めるために持つ
    let bounds: CGRect

    /// points の輪。bounds は points から求める
    init(points: [CGPoint]) {
        self.points = points
        let longitudes = points.map(\.x)
        let latitudes = points.map(\.y)
        let west = longitudes.min() ?? 0
        let south = latitudes.min() ?? 0
        self.bounds = CGRect(x: west, y: south, width: (longitudes.max() ?? 0) - west, height: (latitudes.max() ?? 0) - south)
    }
}

/// アプリに同梱した陸地の形のファイル (scripts/convert-natural-earth-land.py が書いたもの) の中身 fileData を、陸地の輪の並びにして返す。
/// ファイルの形は、輪ごとに点の数 (UInt32) と、点ごとの経度・緯度 (Int16。1/100 度) を並べたもの (どれもリトルエンディアン)。
/// 途中で切れている・空の時は nil (地図なしでページを出すため)
nonisolated func landRings(fileData: Data) -> [LandRing]? {
    guard !fileData.isEmpty else { return nil }
    return fileData.withUnsafeBytes { buffer -> [LandRing]? in
        var offset = 0
        var rings: [LandRing] = []
        while offset < buffer.count {
            guard offset + 4 <= buffer.count else { return nil }
            let pointCount = Int(UInt32(littleEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            offset += 4
            guard pointCount > 0, offset + pointCount * 4 <= buffer.count else { return nil }
            rings.append(
                LandRing(
                    points: (0..<pointCount).map { index in
                        let pointOffset = offset + index * 4
                        return CGPoint(
                            x: Double(Int16(littleEndian: buffer.loadUnaligned(fromByteOffset: pointOffset, as: Int16.self))) / 100,
                            y: Double(Int16(littleEndian: buffer.loadUnaligned(fromByteOffset: pointOffset + 2, as: Int16.self))) / 100
                        )
                    }
                )
            )
            offset += pointCount * 4
        }
        return rings
    }
}

/// アプリに同梱した陸地の形 (SyashinDeFurikaeru/Maps/natural-earth-land-10m.bin) を読んで返す。読めない時は nil。
/// 端末の外と通信しない。読んだ形は呼んだ側が振り返りを開いている間だけ持ち、端末に保存しない
nonisolated func bundledLandRings() -> [LandRing]? {
    guard let url = Bundle.main.url(forResource: "natural-earth-land-10m", withExtension: "bin"), let fileData = try? Data(contentsOf: url) else {
        return nil
    }
    return landRings(fileData: fileData)
}

/// 行った場所のページの地図に塗る 1 つの場所。同じ丸めた座標の場所は、月をまたいで 1 つにまとめる
nonisolated struct RecapMapSpot: Equatable, Sendable {
    /// 場所の座標 (調整する値の桁に丸めたもの)
    let coordinate: RoundedCoordinate
    /// その座標で最初に撮った月 (1〜12)。塗りはこの月の順に現れる
    let month: Int
    /// まとめた写真の枚数 (月をまたいだ合計)
    let photoCount: Int
}

/// monthlyPlaces の場所の座標を小数点以下 coordinateDecimalDigits 桁に丸め、同じ丸めた座標の場所を 1 つにまとめて返す。
/// 並びは丸めた座標が最初に出た順 (月の順)。まとめた場所の月は最初の月、枚数は合計
nonisolated func recapMapSpots(monthlyPlaces: [MonthlyPlace], coordinateDecimalDigits: Int) -> [RecapMapSpot] {
    var spots: [RecapMapSpot] = []
    for place in monthlyPlaces {
        let rounded = RoundedCoordinate(coordinate: place.coordinate, decimalDigits: coordinateDecimalDigits)
        if let index = spots.firstIndex(where: { $0.coordinate == rounded }) {
            spots[index] = RecapMapSpot(coordinate: rounded, month: spots[index].month, photoCount: spots[index].photoCount + place.photoCount)
        } else {
            spots.append(RecapMapSpot(coordinate: rounded, month: place.month, photoCount: place.photoCount))
        }
    }
    return spots
}

/// 地図の 1 つの枠に入れる範囲。経度は西の端から東の端へ (東の端が 180 を超えることがある。日付変更線をまたぐ範囲を 1 つの範囲で表すため)
nonisolated struct RecapMapRegion: Equatable, Sendable {
    /// 西の端の経度 (度)
    let west: Double
    /// 東の端の経度 (度。west より大きい)
    let east: Double
    /// 南の端の緯度 (度)
    let south: Double
    /// 北の端の緯度 (度。south より大きい)
    let north: Double

    /// 経度 longitude・緯度 latitude の点の、枠の幅と高さを 1 とした位置 (左上が 0)。経度は範囲の中心から ±180 度の間に直してから置く
    func unitPoint(longitude: Double, latitude: Double) -> CGPoint {
        CGPoint(
            x: (normalizedLongitude(longitude: longitude, centerLongitude: (west + east) / 2) - west) / (east - west),
            y: (north - latitude) / (north - south)
        )
    }
}

/// longitude を centerLongitude から ±180 度の間の値に直した経度 (日付変更線をまたぐ場所を、centerLongitude の側の続きの値で比べるため)
nonisolated func normalizedLongitude(longitude: Double, centerLongitude: Double) -> Double {
    longitude - 360 * ((longitude - centerLongitude) / 360).rounded()
}

/// 地図の枠の中に塗る 1 つの場所
nonisolated struct RecapMapMark: Equatable, Sendable {
    /// 枠の幅と高さを 1 とした、塗る円の中心 (左上が 0)
    let center: CGPoint
    /// その場所で最初に撮った月 (1〜12)。塗りはこの月の順に現れる
    let month: Int
    /// 写真の量 (地図の中でいちばん写真の多い場所を 1 とした割合。0 より大きく 1 以下)。多いほど濃く・大きく塗る
    let weight: Double
}

/// 地図の 1 つの枠。いちばん写真の多い地域を出す大きい枠か、そこに入らない遠い地域を出す小さい枠
nonisolated struct RecapMapFrame: Equatable, Sendable {
    /// 枠の位置と大きさ。地図の全体の幅と高さを 1 とした割合
    let rect: CGRect
    /// 枠に入れる範囲
    let region: RecapMapRegion
    /// 範囲に入る陸地の形。枠の幅と高さを 1 とした座標 (左上が 0)。穴は偶奇の塗り方 (eoFill) で抜く
    let land: Path
    /// 塗る場所
    let marks: [RecapMapMark]
}

/// 行った場所のページに描く地図。振り返りを開く時に端末の中で作り、開いている間だけ持つ (端末に保存しない)
nonisolated struct RecapPlacesMap: Equatable, Sendable {
    /// 枠の並び。先頭がいちばん写真の多い地域の大きい枠で、その後に遠い地域の小さい枠が写真の多い順に続く。
    /// 小さい枠に入らない地域がある時は、最後の小さい枠が残りの地域をまとめた枠になる (その枠の写真の合計は、前の枠より多いことがある)
    let frames: [RecapMapFrame]
}

/// 地図の全体の幅と高さの比 (幅 / 高さ)。1.2: 画面の幅いっぱいに置いても、下に地名の行を並べる高さが残る見当
nonisolated let recapPlacesMapAspectRatio = 1.2
/// 遠い地域を出す小さい枠の数の上限。3: 地図の下の段に、日本の都市の円が見分けられる大きさの枠を並べられる数。これより多い地域がある時は、最後の小さい枠に残りの地域をまとめて入れる (撮った場所を全部塗るため)
nonisolated let recapPlacesMapMaximumInsetCount = 3
/// 小さい枠がある時の、大きい枠の高さ (地図の全体の高さに対する割合)。0.7: 小さい枠の段 (残りの 0.3 から隙間を引いた高さ) に、円が見分けられる大きさの枠が入る見当
nonisolated let recapPlacesMapMainHeightRatio = 0.7
/// 枠と枠の隙間 (地図の全体の高さに対する割合)。0.025: 枠の角の丸みが重ならない見当
nonisolated let recapPlacesMapFrameGap = 0.025
/// 塗る場所の周りに空ける余白 (範囲の幅と高さに対する片側の割合)。0.18: 写真のいちばん多い場所の円 (枠の短い辺の約 0.11 の半径) が枠の端で切れない見当
nonisolated let recapPlacesMapPaddingRatio = 0.18

/// spots を、どれも 1 つの枠の範囲が経度・緯度とも maximumSpanDegrees 度以内に収まる地域に分けて返す。
/// 写真の多い場所から順に、先にできた地域に入れて範囲が収まればその地域に入れ、どこにも収まらなければ新しい地域を作る。
/// 地域の並びは写真の多い順 (合計の枚数。同じなら先にできた地域が先)。経度は地域の最初の場所の経度から ±180 度の間に直して比べる (日付変更線をまたぐ地域を 1 つにするため)
nonisolated func recapMapRegionGroups(spots: [RecapMapSpot], maximumSpanDegrees: Double) -> [[RecapMapSpot]] {
    var groups: [[RecapMapSpot]] = []
    for spot in spots.enumerated().sorted(by: { ($1.element.photoCount, $0.offset) < ($0.element.photoCount, $1.offset) }).map(\.element) {
        if let index = groups.firstIndex(where: { group in
            let longitudes = (group + [spot]).map { normalizedLongitude(longitude: $0.coordinate.longitude, centerLongitude: group[0].coordinate.longitude) }
            let latitudes = (group + [spot]).map(\.coordinate.latitude)
            return longitudes.max()! - longitudes.min()! <= maximumSpanDegrees && latitudes.max()! - latitudes.min()! <= maximumSpanDegrees
        }) {
            groups[index].append(spot)
        } else {
            groups.append([spot])
        }
    }
    return groups.enumerated()
        .sorted { ($1.element.map(\.photoCount).reduce(0, +), $0.offset) < ($0.element.map(\.photoCount).reduce(0, +), $1.offset) }
        .map(\.element)
}

/// 地図の 1 つの枠の範囲の幅の下限 (度)。0.01: 同梱した陸地の形と座標の刻み (1/100 度)。幅が 0 の範囲では、地図の座標を幅で割れない
nonisolated let recapMapSmallestSpanDegrees = 0.01

/// spots がすべて入る範囲を、幅と高さの比 aspectRatio (幅 / 高さ。地図の上の見かけの比) の枠に合わせて返す。
/// 範囲は、場所を囲む四角 (経度・緯度とも最低 minimumSpanDegrees 度。minimumSpanDegrees が recapMapSmallestSpanDegrees より小さい時は recapMapSmallestSpanDegrees 度) の周りに recapPlacesMapPaddingRatio の余白を足し、短い側を広げて枠の比に合わせる。
/// 経度の幅は、中心の緯度で東西の 1 度が縮む分 (cos) を足して比べる (高緯度の地域が横に伸びて見えないため)。
/// 経度の範囲は、場所どうしのいちばん広い経度の隙間の反対側 (場所が全部入るいちばん短い弧) から取り、場所の並びで変わらない。
/// 範囲の幅は 360 度まで (超える時は枠の比を保って緯度の幅も同じ割合で縮める。同じ陸地を 1 つの枠に 2 回描かないため) にし、
/// 緯度の幅が 180 度以下の時は、範囲が北極・南極を越えないように中心をずらす。
/// 180 度を超える時 (南北に極の近くまで離れた場所、または東西に広く離れた場所を枠の比に合わせた時) は幅を縮めず、
/// 極の外まで範囲に入れる (極の外は陸地が無く空白で描かれる)。幅を 180 度に縮めると、端の場所の周りの余白が無くなって円が枠で切れ、
/// 場所が入るように経度の幅を残すと枠の比が崩れて陸地が歪むため
nonisolated func recapMapRegion(spots: [RecapMapSpot], aspectRatio: Double, minimumSpanDegrees: Double) -> RecapMapRegion {
    let longitudes = shortestArcLongitudes(longitudes: spots.map(\.coordinate.longitude))
    let latitudes = spots.map(\.coordinate.latitude)
    let centerLongitude = (longitudes.min()! + longitudes.max()!) / 2
    let centerLatitude = (latitudes.min()! + latitudes.max()!) / 2
    // 0.1: 極の近く (緯度 84 度より上) で経度の幅が際限なく広がらないための下限
    let longitudeScale = max(cos(centerLatitude * .pi / 180), 0.1)
    let paddingScale = 1 + 2 * recapPlacesMapPaddingRatio
    var latitudeSpan = max(latitudes.max()! - latitudes.min()!, minimumSpanDegrees, recapMapSmallestSpanDegrees) * paddingScale
    var longitudeSpan = max((longitudes.max()! - longitudes.min()!) * longitudeScale, minimumSpanDegrees, recapMapSmallestSpanDegrees) * paddingScale
    if longitudeSpan / latitudeSpan < aspectRatio {
        longitudeSpan = latitudeSpan * aspectRatio
    } else {
        latitudeSpan = longitudeSpan / aspectRatio
    }
    longitudeSpan /= longitudeScale
    if longitudeSpan > 360 {
        latitudeSpan *= 360 / longitudeSpan
        longitudeSpan = 360
    }
    let shiftedCenterLatitude = latitudeSpan > 180 ? 0 : min(max(centerLatitude, -90 + latitudeSpan / 2), 90 - latitudeSpan / 2)
    return RecapMapRegion(
        west: centerLongitude - longitudeSpan / 2,
        east: centerLongitude + longitudeSpan / 2,
        south: shiftedCenterLatitude - latitudeSpan / 2,
        north: shiftedCenterLatitude + latitudeSpan / 2
    )
}

/// longitudes を、全部が入るいちばん短い弧の西の端から東へ続く値 (西の端以上、西の端 + 360 未満) に直して返す。
/// 弧は、並べた経度の隣どうし (日付変更線を回る隙間も含む) のいちばん広い隙間の反対側。同じ広さの隙間が複数ある時は、西経 180 度から東へ数えて先の隙間で切る
nonisolated func shortestArcLongitudes(longitudes: [Double]) -> [Double] {
    let sorted = longitudes.map { normalizedLongitude(longitude: $0, centerLongitude: 0) }.sorted()
    guard let first = sorted.first else { return [] }
    let gaps = zip(sorted, sorted.dropFirst() + [first + 360]).map { $1 - $0 }
    let west = sorted[(gaps.indices.max { gaps[$0] < gaps[$1] }! + 1) % sorted.count]
    return longitudes.map { longitude in
        let value = normalizedLongitude(longitude: longitude, centerLongitude: 0)
        return value < west ? value + 360 : value
    }
}

/// 点を残す間隔 (枠の幅と高さを 1 とした値)。前に残した点からこれより近い点は描かない。
/// 0.002: いちばん大きい枠 (共有の画像で幅約 830 ピクセル) で 2 ピクセルに満たない間隔で、海岸線の形が変わって見えない見当
nonisolated private let landPointSpacing = 0.002
/// 枠の外の点を寄せる範囲 (枠の幅と高さを 1 とした値の、枠の外へはみ出してよい幅)。
/// 0.5: 同梱した陸地の形の隣り合う点は数 km 以内で、いちばん狭い枠の範囲 (約 150 km) の半分より短いため、寄せても枠の中に見える線は変わらない
nonisolated private let landClampMargin = 0.5

/// landRings のうち region に入る輪を、枠の幅と高さを 1 とした座標の形にして返す。
/// 日付変更線をまたぐ範囲のために、輪を東西に 360 度ずらしたものも見る。枠から遠い点は枠の周りに寄せ、近すぎる点は省く (描く点の数を減らすため)
nonisolated func recapMapLandPath(landRings: [LandRing], region: RecapMapRegion) -> Path {
    var path = Path()
    for ring in landRings {
        for shift in [-360.0, 0, 360] where ring.bounds.maxX + shift >= region.west && ring.bounds.minX + shift <= region.east && ring.bounds.maxY >= region.south && ring.bounds.minY <= region.north {
            var points: [CGPoint] = []
            for point in ring.points {
                let unit = CGPoint(
                    x: min(max((point.x + shift - region.west) / (region.east - region.west), -landClampMargin), 1 + landClampMargin),
                    y: min(max((region.north - point.y) / (region.north - region.south), -landClampMargin), 1 + landClampMargin)
                )
                if let last = points.last, abs(unit.x - last.x) < landPointSpacing, abs(unit.y - last.y) < landPointSpacing {
                    continue
                }
                points.append(unit)
            }
            guard points.count >= 3 else { continue }
            path.addLines(points)
            path.closeSubpath()
        }
    }
    return path
}

/// spots を塗った地図を、landRings の陸地の形で作って返す。spots が空の時は nil。
/// いちばん写真の多い地域 (recapMapRegionGroups の先頭) を大きい枠に出し、そこに入らない遠い地域を、写真の多い順に recapPlacesMapMaximumInsetCount 個まで下の段の小さい枠に出す。
/// それより地域が多い時は、最後の小さい枠に残りの地域をまとめて入れ、その枠の範囲をまとめた場所が全部入る広さにする (どの場所も塗るため)。
/// まとめた最後の枠を除き、1 つの枠の範囲は経度・緯度とも tuning.placesMapMaximumSpanDegrees 度以内の場所を集め、最低 tuning.placesMapMinimumSpanDegrees 度の広さにする (1 つの街だけの年でも周りの海岸線が見えるため)
nonisolated func recapPlacesMap(spots: [RecapMapSpot], landRings: [LandRing], tuning: RecapTuning) -> RecapPlacesMap? {
    guard let maximumPhotoCount = spots.map(\.photoCount).max(), maximumPhotoCount > 0 else { return nil }
    let regionGroups = recapMapRegionGroups(spots: spots, maximumSpanDegrees: tuning.placesMapMaximumSpanDegrees)
    let groups =
        regionGroups.count <= 1 + recapPlacesMapMaximumInsetCount
        ? regionGroups
        : Array(regionGroups.prefix(recapPlacesMapMaximumInsetCount)) + [regionGroups.dropFirst(recapPlacesMapMaximumInsetCount).flatMap { $0 }]
    let insetCount = groups.count - 1
    let insetHeight = 1 - recapPlacesMapMainHeightRatio - recapPlacesMapFrameGap
    // 小さい枠は大きい枠と同じ比 (recapPlacesMapAspectRatio) にする。地図の全体の幅と高さの比も同じため、幅と高さの割合は同じ値になる
    let insetWidth = insetHeight
    let insetGap = recapPlacesMapFrameGap / recapPlacesMapAspectRatio
    // 小さい枠の段は左右の中央に寄せる
    let insetsLeft = (1 - Double(insetCount) * insetWidth - Double(max(insetCount - 1, 0)) * insetGap) / 2
    return RecapPlacesMap(
        frames: zip(
            groups,
            insetCount == 0
                ? [CGRect(x: 0, y: 0, width: 1, height: 1)]
                : [CGRect(x: 0, y: 0, width: 1, height: recapPlacesMapMainHeightRatio)]
                    + (0..<insetCount).map { index in
                        CGRect(x: insetsLeft + Double(index) * (insetWidth + insetGap), y: 1 - insetHeight, width: insetWidth, height: insetHeight)
                    }
        ).map { group, rect in
            let region = recapMapRegion(
                spots: group,
                aspectRatio: rect.width * recapPlacesMapAspectRatio / rect.height,
                minimumSpanDegrees: tuning.placesMapMinimumSpanDegrees
            )
            return RecapMapFrame(
                rect: rect,
                region: region,
                land: recapMapLandPath(landRings: landRings, region: region),
                marks: group.map { spot in
                    RecapMapMark(
                        center: region.unitPoint(longitude: spot.coordinate.longitude, latitude: spot.coordinate.latitude),
                        month: spot.month,
                        weight: Double(spot.photoCount) / Double(maximumPhotoCount)
                    )
                }
            )
        }
    )
}

/// photos から year 年の月ごとの代表の場所を tuning の値 (月ごとに出す場所の数・同じ場所とみなす距離・座標を丸める桁) で選び、loadLandRings の陸地の形に塗った地図を返す。
/// 地名を求める処理 (loadRecapPlaces) と同じ場所を選ぶが、地名が付かなかった場所も塗る (地図は端末の中で描き、地名の有無と関係なく撮った場所を示せるため)。
/// 位置情報のある写真が無い時は陸地の形を読まずに nil、陸地の形を読めない時も nil (地図なしでページを出す)
/// @concurrent: 陸地の形 (約 1.7 MB) の読み込みは重い同期の処理で、呼んだ側 (振り返りを開く画面、MainActor) で動くと待つ間の画面の動きが止まるため、呼んだ側の外で動かす
@concurrent nonisolated func loadRecapPlacesMap(
    photos: [LibraryPhoto],
    year: Int,
    calendar: Calendar,
    tuning: RecapTuning,
    loadLandRings: @Sendable () async -> [LandRing]?
) async -> RecapPlacesMap? {
    let spots = recapMapSpots(
        monthlyPlaces: monthlyPlaces(
            photos: photos,
            year: year,
            calendar: calendar,
            placesPerMonth: tuning.placesPerMonth,
            samePlaceDistanceKilometers: tuning.samePlaceDistanceKilometers
        ),
        coordinateDecimalDigits: tuning.coordinateDecimalDigits
    )
    guard !spots.isEmpty, let rings = await loadLandRings() else { return nil }
    return recapPlacesMap(spots: spots, landRings: rings, tuning: tuning)
}
