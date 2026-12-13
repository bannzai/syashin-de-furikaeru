import CoreGraphics
import Foundation
import SwiftUI
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 行った場所のページの地図を作る処理 (陸地の形の読み込み・場所のまとめ・枠の分け方・範囲・陸地の切り出し・塗りの現れ方) のテスト
struct RecapPlacesMapTests {
    /// 2026 年の month 月 day 日に、緯度 latitude・経度 longitude で撮った写真
    private func photo(identifier: String, month: Int, day: Int, latitude: Double, longitude: Double) -> LibraryPhoto {
        LibraryPhoto(
            localIdentifier: identifier,
            creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!,
            isFavorite: false,
            isScreenshot: false,
            location: PhotoCoordinate(latitude: latitude, longitude: longitude)
        )
    }

    /// 緯度 latitude・経度 longitude (小数点以下 2 桁に丸める) で month 月に最初に撮った、photoCount 枚の場所
    private func spot(latitude: Double, longitude: Double, month: Int = 1, photoCount: Int = 1) -> RecapMapSpot {
        RecapMapSpot(coordinate: RoundedCoordinate(coordinate: PhotoCoordinate(latitude: latitude, longitude: longitude), decimalDigits: 2), month: month, photoCount: photoCount)
    }

    /// 経度・緯度 (度) の点を並べた、陸地の形のファイルの 1 つの輪のバイト列 (点の数の UInt32 と、点ごとの 1/100 度の Int16 の経度・緯度。リトルエンディアン)
    private func ringData(points: [(Int16, Int16)]) -> Data {
        var data = Data()
        withUnsafeBytes(of: UInt32(points.count).littleEndian) { data.append(contentsOf: $0) }
        for (longitude, latitude) in points {
            withUnsafeBytes(of: longitude.littleEndian) { data.append(contentsOf: $0) }
            withUnsafeBytes(of: latitude.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }

    /// 陸地の形のファイルを、輪ごとの点の並び (1/100 度を度に直したもの) と、点を囲む四角に読む。負の経度・緯度 (西経・南緯) も読む
    @Test func landRingsReadsRingsAndBounds() throws {
        let rings = try #require(landRings(fileData: ringData(points: [(13950, 3530), (13955, 3530), (-11824, -3405)]) + ringData(points: [(0, 0), (100, 0), (0, 100)])))
        #expect(rings.count == 2)
        #expect(rings[0].points == [CGPoint(x: 139.5, y: 35.3), CGPoint(x: 139.55, y: 35.3), CGPoint(x: -118.24, y: -34.05)])
        #expect(rings[0].bounds == CGRect(x: -118.24, y: -34.05, width: 139.55 + 118.24, height: 35.3 + 34.05))
        #expect(rings[1].points == [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)])
    }

    /// 空のファイル・途中で切れたファイル (点の数に足りない・点の数の途中)・点の数が 0 の輪は読めない (nil) として、地図なしでページを出す
    @Test func landRingsRejectsBrokenData() {
        let ring = ringData(points: [(0, 0), (100, 0), (0, 100)])
        #expect(landRings(fileData: Data()) == nil)
        #expect(landRings(fileData: ring.dropLast(1)) == nil)
        #expect(landRings(fileData: ring + Data([1, 0])) == nil)
        #expect(landRings(fileData: ringData(points: [])) == nil)
    }

    /// アプリに同梱した陸地の形を読める。日本の本州 (鎌倉市の 35.32 度・139.55 度) と台湾 (台北市) とアメリカの西海岸 (ロサンゼルス) を含み、海の上 (太平洋の真ん中) を含む陸地の輪は小さい島だけ
    @Test func bundledLandRingsContainsKnownLand() throws {
        let rings = try #require(bundledLandRings())
        // 1000: 同梱した Natural Earth の 10m の陸地の形は、面になる輪が 6,000 を超える (scripts/convert-natural-earth-land.py で変換した時の数)。半分ほどしか読めなければ壊れている
        #expect(rings.count > 1000)
        for (longitude, latitude) in [(139.55, 35.32), (121.56, 25.03), (-118.24, 34.05)] {
            #expect(rings.contains { $0.bounds.contains(CGPoint(x: longitude, y: latitude)) && $0.bounds.width > 1 })
        }
    }

    /// 同じ丸めた座標の場所は月をまたいで 1 つにまとめ、枚数を足し、月は最初の月のままにする。座標が違えば別の場所で、最初に出た順に並ぶ
    @Test func recapMapSpotsMergesSameRoundedCoordinate() {
        #expect(
            recapMapSpots(
                monthlyPlaces: [
                    MonthlyPlace(month: 1, coordinate: PhotoCoordinate(latitude: 35.3191, longitude: 139.5467), photoCount: 3),
                    MonthlyPlace(month: 2, coordinate: PhotoCoordinate(latitude: 36.5613, longitude: 136.6562), photoCount: 2),
                    MonthlyPlace(month: 5, coordinate: PhotoCoordinate(latitude: 35.3194, longitude: 139.5471), photoCount: 4),
                ],
                coordinateDecimalDigits: 2
            ) == [spot(latitude: 35.32, longitude: 139.55, month: 1, photoCount: 7), spot(latitude: 36.56, longitude: 136.66, month: 2, photoCount: 2)]
        )
        #expect(recapMapSpots(monthlyPlaces: [], coordinateDecimalDigits: 2).isEmpty)
    }

    /// 日本の中の場所と台北市は 40 度の範囲に入る 1 つの地域、ロサンゼルスは別の地域。地域は写真の合計の多い順に並ぶ
    @Test func regionGroupsSplitFarPlaces() {
        let kamakura = spot(latitude: 35.32, longitude: 139.55, photoCount: 5)
        let sapporo = spot(latitude: 43.06, longitude: 141.35, photoCount: 1)
        let taipei = spot(latitude: 25.03, longitude: 121.56, photoCount: 1)
        let losAngeles = spot(latitude: 34.05, longitude: -118.24, photoCount: 10)
        #expect(recapMapRegionGroups(spots: [kamakura, sapporo, taipei, losAngeles], maximumSpanDegrees: 40) == [[losAngeles], [kamakura, sapporo, taipei]])
    }

    /// 範囲の上限ちょうどの 2 か所は 1 つの地域、上限を少し超えると別の地域になる
    @Test func regionGroupsBoundary() {
        #expect(recapMapRegionGroups(spots: [spot(latitude: 0, longitude: 0), spot(latitude: 0, longitude: 40)], maximumSpanDegrees: 40).count == 1)
        #expect(recapMapRegionGroups(spots: [spot(latitude: 0, longitude: 0), spot(latitude: 0, longitude: 40.01)], maximumSpanDegrees: 40).count == 2)
        #expect(recapMapRegionGroups(spots: [spot(latitude: 0, longitude: 0), spot(latitude: 40.01, longitude: 0)], maximumSpanDegrees: 40).count == 2)
        #expect(recapMapRegionGroups(spots: [], maximumSpanDegrees: 40).isEmpty)
    }

    /// 日付変更線の両側 (東経 179.5 度と西経 179.5 度、実際は 1 度しか離れていない) は 1 つの地域で、範囲は日付変更線をまたぐ狭い範囲になる
    @Test func regionAcrossAntimeridian() {
        let groups = recapMapRegionGroups(spots: [spot(latitude: -17, longitude: 179.5), spot(latitude: -17, longitude: -179.5)], maximumSpanDegrees: 40)
        #expect(groups.count == 1)
        let region = recapMapRegion(spots: groups[0], aspectRatio: 1.2, minimumSpanDegrees: 1)
        #expect(region.east - region.west < 10)
        for point in [region.unitPoint(longitude: 179.5, latitude: -17), region.unitPoint(longitude: -179.5, latitude: -17)] {
            #expect((0...1).contains(point.x))
            #expect((0...1).contains(point.y))
        }
    }

    /// 1 つの街だけの時は、範囲の下限 (1 度) に余白を足した広さで、その場所を中心にし、枠の比 (地図の上の見かけの比) に合わせる
    @Test func regionForSingleCityUsesMinimumSpan() {
        let region = recapMapRegion(spots: [spot(latitude: 35.32, longitude: 139.55)], aspectRatio: 1.2, minimumSpanDegrees: 1)
        #expect(abs((region.north + region.south) / 2 - 35.32) < 0.0001)
        #expect(abs((region.east + region.west) / 2 - 139.55) < 0.0001)
        #expect(abs((region.north - region.south) - (1 + 2 * recapPlacesMapPaddingRatio)) < 0.0001)
        // 東西の 1 度は緯度 35.32 度で cos(35.32°) 倍に縮むため、経度の幅はその分広い
        #expect(abs((region.east - region.west) * cos(35.32 * .pi / 180) / (region.north - region.south) - 1.2) < 0.0001)
        let center = region.unitPoint(longitude: 139.55, latitude: 35.32)
        #expect(abs(center.x - 0.5) < 0.0001)
        #expect(abs(center.y - 0.5) < 0.0001)
    }

    /// 範囲の下限に 0 を渡しても (開発者メニューの入力は止めるが、呼ぶ側が渡しても)、1 つの街だけの範囲は幅が 0 にならず、場所が枠の真ん中に置ける
    @Test func regionWithZeroMinimumSpanKeepsWidth() {
        let region = recapMapRegion(spots: [spot(latitude: 35.32, longitude: 139.55)], aspectRatio: 1.2, minimumSpanDegrees: 0)
        #expect(abs((region.north - region.south) - recapMapSmallestSpanDegrees * (1 + 2 * recapPlacesMapPaddingRatio)) < 0.0001)
        #expect(region.east > region.west)
        let center = region.unitPoint(longitude: 139.55, latitude: 35.32)
        #expect(abs(center.x - 0.5) < 0.0001)
        #expect(abs(center.y - 0.5) < 0.0001)
    }

    /// 極に近い緯度でも、経度の幅は東西の 1 度の縮み (cos) を 0.1 で止めた分までしか広げない
    @Test func regionNearPoleLimitsLongitudeSpan() {
        let region = recapMapRegion(spots: [spot(latitude: 89, longitude: 0)], aspectRatio: 1.2, minimumSpanDegrees: 2)
        // cos(89°) は約 0.017 で、止めないと経度の幅が 180 度を超える
        #expect(abs((region.east - region.west) - 2 * (1 + 2 * recapPlacesMapPaddingRatio) * 1.2 / 0.1) < 0.0001)
    }

    /// 世界に散った場所 (リオデジャネイロ・デリー・シドニー) は、並びを入れ替えても同じ範囲になり、範囲は全部が入るいちばん短い弧 (リオから東へシドニーまで) から取る
    @Test func regionUsesShortestArcRegardlessOfOrder() {
        let rio = spot(latitude: -22.91, longitude: -43.17)
        let delhi = spot(latitude: 28.61, longitude: 77.21)
        let sydney = spot(latitude: -33.87, longitude: 151.21)
        let regions = [[rio, delhi, sydney], [delhi, sydney, rio], [sydney, rio, delhi]].map { recapMapRegion(spots: $0, aspectRatio: 1.2, minimumSpanDegrees: 1) }
        #expect(regions.allSatisfy { $0 == regions[0] })
        #expect(regions[0].east - regions[0].west <= 360)
        for spot in [rio, delhi, sydney] {
            let point = regions[0].unitPoint(longitude: spot.coordinate.longitude, latitude: spot.coordinate.latitude)
            #expect((0...1).contains(point.x))
            #expect((0...1).contains(point.y))
        }
    }

    /// 経度で 270 度に広がる場所 (赤道の上の 0・90・180・-90 度) は、余白を足すと 360 度を超えるため、範囲の幅を 360 度で止める (同じ陸地を 1 つの枠に 2 回描かないため)。場所はどれも枠の中に入る
    @Test func regionLimitsLongitudeSpanToWholeWorld() {
        let spots = [0.0, 90, 180, -90].map { spot(latitude: 0, longitude: $0) }
        let region = recapMapRegion(spots: spots, aspectRatio: 1.2, minimumSpanDegrees: 1)
        #expect(abs((region.east - region.west) - 360) < 0.0001)
        for spot in spots {
            let point = region.unitPoint(longitude: spot.coordinate.longitude, latitude: spot.coordinate.latitude)
            #expect((0...1).contains(point.x))
            #expect((0...1).contains(point.y))
        }
    }

    /// 北極に近い 1 か所 (緯度 89 度) は、範囲が北極を越えないように中心を南へずらし、北の端を 90 度にする。場所は枠の中に入る
    @Test func regionStaysWithinPoles() {
        let region = recapMapRegion(spots: [spot(latitude: 89, longitude: 0)], aspectRatio: 1.2, minimumSpanDegrees: 2)
        #expect(abs(region.north - 90) < 0.0001)
        #expect((0...1).contains(region.unitPoint(longitude: 0, latitude: 89).y))
    }

    /// 南北に極の近くまで離れた場所 (緯度 −80 度と 80 度) は、余白を足すと 180 度を超えるが、範囲を北極から南極までに止め、場所は枠の中に入る。
    /// 経度にも離れた場所 (0 度と 100 度) を混ぜ、緯度に合わせて経度の幅を縮めても場所の経度の広がりより狭くならないことを確かめる
    @Test(arguments: [[0.0, 0], [0.0, 100]])
    func regionLimitsLatitudeSpanToPoles(longitudes: [Double]) {
        let spots = zip([-80.0, 80], longitudes).map { spot(latitude: $0, longitude: $1) }
        let region = recapMapRegion(spots: spots, aspectRatio: 1.2, minimumSpanDegrees: 2)
        #expect(region.north <= 90.0001)
        #expect(region.south >= -90.0001)
        for spot in spots {
            let point = region.unitPoint(longitude: spot.coordinate.longitude, latitude: spot.coordinate.latitude)
            #expect((0...1).contains(point.x))
            #expect((0...1).contains(point.y))
        }
    }

    /// 南北に長い場所の並び (札幌と福岡) は、緯度の幅に余白を足した範囲になり、どの場所も枠の中 (余白の内側) に入る
    @Test func regionContainsAllSpotsWithPadding() {
        let spots = [spot(latitude: 43.06, longitude: 141.35), spot(latitude: 33.59, longitude: 130.40)]
        let region = recapMapRegion(spots: spots, aspectRatio: 1.2, minimumSpanDegrees: 1)
        for spot in spots {
            let point = region.unitPoint(longitude: spot.coordinate.longitude, latitude: spot.coordinate.latitude)
            #expect((0.1...0.9).contains(point.x))
            #expect((0.1...0.9).contains(point.y))
        }
    }

    /// 範囲に重なる陸地の輪だけを、枠の幅と高さを 1 とした座標で描く。範囲から遠い輪は描かない。日付変更線の反対側にある輪は 360 度ずらして描く
    @Test func landPathKeepsOnlyRingsInRegion() {
        let region = RecapMapRegion(west: 170, east: 190, south: -10, north: 10)
        // 範囲から遠い輪 (経度 0〜1 度)
        #expect(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1)])], region: region).isEmpty)
        // 範囲の中の輪 (経度 175〜176 度・緯度 0〜1 度)
        let insideBounds = recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 175, y: 0), CGPoint(x: 176, y: 0), CGPoint(x: 175, y: 1)])], region: region).boundingRect
        #expect(abs(insideBounds.minX - 0.25) < 0.0001)
        #expect(abs(insideBounds.maxY - 0.5) < 0.0001)
        // 日付変更線の反対側の輪 (西経 175〜174 度。東経に直すと 185〜186 度)
        #expect(abs(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: -175, y: 0), CGPoint(x: -174, y: 0), CGPoint(x: -175, y: 1)])], region: region).boundingRect.minX - 0.75) < 0.0001)
    }

    /// 緯度の側だけが範囲から外れる輪 (経度は範囲に重なる) も描かない
    @Test func landPathSkipsRingsOutsideLatitude() {
        let region = RecapMapRegion(west: 0, east: 10, south: 0, north: 10)
        #expect(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 1, y: 50), CGPoint(x: 5, y: 50), CGPoint(x: 1, y: 55)])], region: region).isEmpty)
        #expect(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 1, y: -55), CGPoint(x: 5, y: -55), CGPoint(x: 1, y: -50)])], region: region).isEmpty)
    }

    /// 前に残した点から縦横とも枠の 0.002 より近い点は省き、省いて 3 点より少なくなった輪は描かない
    @Test func landPathDropsClosePointsAndTinyRings() {
        let region = RecapMapRegion(west: 0, east: 10, south: 0, north: 10)
        var expectedPath = Path()
        expectedPath.addLines([CGPoint(x: 0.1, y: 0.9), CGPoint(x: 0.5, y: 0.9), CGPoint(x: 0.5, y: 0.5)])
        expectedPath.closeSubpath()
        // 経度 1.01 度の点は、前の点 (1 度) から枠の幅の 0.001 しか離れていない
        #expect(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 1, y: 1), CGPoint(x: 1.01, y: 1), CGPoint(x: 5, y: 1), CGPoint(x: 5, y: 5)])], region: region) == expectedPath)
        // 3 点とも枠の 0.002 より近い輪は 1 点しか残らない
        #expect(recapMapLandPath(landRings: [LandRing(points: [CGPoint(x: 1, y: 1), CGPoint(x: 1.01, y: 1), CGPoint(x: 1, y: 1.01)])], region: region).isEmpty)
    }

    /// 枠から遠い点は、枠の幅と高さの 0.5 だけ外まで寄せて描く (枠の中の点の位置は変えない)
    @Test func landPathClampsFarPointsNearFrame() {
        let bounds = recapMapLandPath(
            landRings: [LandRing(points: [CGPoint(x: 1, y: 1), CGPoint(x: 50, y: 1), CGPoint(x: 1, y: -40), CGPoint(x: 1, y: 5)])],
            region: RecapMapRegion(west: 0, east: 10, south: 0, north: 10)
        ).boundingRect
        #expect(abs(bounds.minX - 0.1) < 0.0001)
        #expect(abs(bounds.maxX - 1.5) < 0.0001)
        #expect(abs(bounds.minY - 0.5) < 0.0001)
        #expect(abs(bounds.maxY - 1.5) < 0.0001)
    }

    /// 場所が無い時は地図を作らない
    @Test func placesMapIsNilWithoutSpots() {
        #expect(recapPlacesMap(spots: [], landRings: [], tuning: .standard) == nil)
    }

    /// 1 つの地域だけの時は、地図の全体を 1 つの枠にする。いちばん写真の多い場所の重みが 1 で、ほかは枚数の割合
    @Test func placesMapWithOneRegionUsesWholeMap() throws {
        let map = try #require(recapPlacesMap(spots: [spot(latitude: 35.32, longitude: 139.55, photoCount: 4), spot(latitude: 35.01, longitude: 135.77, month: 3, photoCount: 1)], landRings: [], tuning: .standard))
        #expect(map.frames.count == 1)
        #expect(map.frames[0].rect == CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(map.frames[0].marks.map(\.weight) == [1, 0.25])
        #expect(map.frames[0].marks.map(\.month) == [1, 3])
    }

    /// 地域が大きい枠と小さい枠の数 (1 + 3) ちょうどの時は、どの地域もまとめずに自分の枠に出す
    @Test func placesMapKeepsEachRegionInOwnFrameUpToLimit() throws {
        let map = try #require(
            recapPlacesMap(
                spots: [
                    spot(latitude: 35.32, longitude: 139.55, photoCount: 10),
                    spot(latitude: 34.05, longitude: -118.24, photoCount: 5),
                    spot(latitude: 48.86, longitude: 2.35, photoCount: 4),
                    spot(latitude: -22.91, longitude: -43.17, photoCount: 3),
                ], landRings: [], tuning: .standard))
        #expect(map.frames.map(\.marks.count) == [1, 1, 1, 1])
        #expect(map.frames.flatMap(\.marks).map(\.weight) == [1, 0.5, 0.4, 0.3])
    }

    /// 遠い地域は下の段の小さい枠に、写真の多い順に 3 つまで出す。6 つの地域 (日本・アメリカの西海岸・ヨーロッパ・南アメリカ・アフリカ・オーストラリア) の時は、
    /// 少ない 3 つ (南アメリカ・アフリカ・オーストラリア) を最後の小さい枠にまとめ、撮った場所を全部塗る。どの枠も地図の全体 (幅と高さを 1) の中にあり、枠どうしは重ならない
    @Test func placesMapPutsRemainingRegionsInLastInset() throws {
        let map = try #require(
            recapPlacesMap(
                spots: [
                    spot(latitude: 35.32, longitude: 139.55, photoCount: 10),
                    spot(latitude: 34.05, longitude: -118.24, photoCount: 5),
                    spot(latitude: 48.86, longitude: 2.35, photoCount: 4),
                    spot(latitude: -22.91, longitude: -43.17, photoCount: 3),
                    spot(latitude: -33.92, longitude: 18.42, photoCount: 2),
                    spot(latitude: -33.87, longitude: 151.21, photoCount: 1),
                ], landRings: [], tuning: .standard))
        #expect(map.frames.count == 1 + recapPlacesMapMaximumInsetCount)
        #expect(map.frames.map(\.marks.count) == [1, 1, 1, 3])
        #expect(abs(map.frames[0].rect.height - recapPlacesMapMainHeightRatio) < 0.0001)
        let bounds = CGRect(x: 0, y: 0, width: 1, height: 1).insetBy(dx: -0.0001, dy: -0.0001)
        for (index, frame) in map.frames.enumerated() {
            #expect(bounds.contains(frame.rect))
            for other in map.frames.dropFirst(index + 1) {
                #expect(!frame.rect.insetBy(dx: 0.0001, dy: 0.0001).intersects(other.rect))
            }
            for mark in frame.marks {
                #expect((0...1).contains(mark.center.x))
                #expect((0...1).contains(mark.center.y))
            }
        }
        // 重みは 10 枚に対する割合。最後の枠に、リオデジャネイロ (3 枚)・ケープタウン (2 枚)・シドニー (1 枚) が写真の多い順に入る
        #expect(map.frames.flatMap(\.marks).map(\.weight) == [1, 0.5, 0.4, 0.3, 0.2, 0.1])
    }

    /// 位置情報のある写真が無い時は、陸地の形を読まずに地図を作らない
    @Test func loadPlacesMapSkipsLandWithoutLocations() async {
        let loadCount = LoadCounter()
        #expect(
            await loadRecapPlacesMap(
                photos: [LibraryPhoto(localIdentifier: "no-location", creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!, isFavorite: false, isScreenshot: false)],
                year: 2026,
                calendar: tokyoCalendar,
                tuning: .standard
            ) {
                loadCount.count.withLock { $0 += 1 }
                return []
            } == nil
        )
        #expect(loadCount.count.withLock { $0 } == 0)
    }

    /// 陸地の形を読めない時は地図を作らない (地図なしでページを出す)。読めた時は、月ごとの代表の場所を丸めた座標で塗った地図を作る
    @Test func loadPlacesMapUsesMonthlyPlaces() async throws {
        let photos = [
            photo(identifier: "kamakura-1", month: 1, day: 3, latitude: 35.3191, longitude: 139.5467),
            photo(identifier: "kamakura-2", month: 1, day: 4, latitude: 35.3192, longitude: 139.5468),
            photo(identifier: "kanazawa", month: 3, day: 3, latitude: 36.5613, longitude: 136.6562),
        ]
        #expect(await loadRecapPlacesMap(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { nil } == nil)
        let map = try #require(await loadRecapPlacesMap(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { [] })
        #expect(map.frames.count == 1)
        #expect(map.frames[0].marks.map(\.month) == [1, 3])
        #expect(map.frames[0].marks.map(\.weight) == [1, 0.5])
    }

    /// 振り返りを開く画面 (MainActor) から呼んでも、陸地の形はメインのスレッドの外で読む (1.7 MB の形の読み込みで、待つ間の画面の動きを止めないため)
    @MainActor @Test func loadPlacesMapReadsLandRingsOffMainThread() async {
        let readOnMainThread = Mutex<Bool?>(nil)
        _ = await loadRecapPlacesMap(
            photos: [photo(identifier: "kyoto", month: 1, day: 1, latitude: 35.0116, longitude: 135.7681)],
            year: 2026,
            calendar: tokyoCalendar,
            tuning: .standard
        ) {
            readOnMainThread.withLock { $0 = isOnMainThread() }
            return []
        }
        #expect(readOnMainThread.withLock { $0 } == false)
    }

    /// 塗りは数え上がりに合わせて 1 月から順に現れ、ページが出た時はどの月も 0、数え上がりが終わるとどの月も 1
    @Test func markAppearanceFollowsCountUp() {
        let countUpSeconds = RecapTuning.standard.countUpSeconds
        let start = recapMapMarkAppearance(elapsedSeconds: 0, countUpSeconds: countUpSeconds)
        let end = recapMapMarkAppearance(elapsedSeconds: countUpSeconds, countUpSeconds: countUpSeconds)
        #expect((1...12).allSatisfy { start($0) == 0 })
        #expect((1...12).allSatisfy { end($0) == 1 })
        let middle = recapMapMarkAppearance(elapsedSeconds: countUpSeconds / 2, countUpSeconds: countUpSeconds)
        #expect(middle(1) > 0)
        #expect(middle(1) >= middle(6))
        #expect(middle(12) < 1)
    }

    /// 共有の画像 (1080 × 1920) に書き出した行った場所のページに地図が入る。1 つの街だけの時の円の中心のピクセルが、円の色 (黄緑) になる
    @MainActor @Test func exportedImageContainsMap() async throws {
        registerRecapFonts()
        let photos = await SampleRecapPhotoLibrary(placeSet: .singleCity).photos(year: 2026, calendar: tokyoCalendar)
        let places = await loadRecapPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { sampleRecapPlaceName(coordinate: $0, placeSet: .singleCity) }
        let map = try #require(await loadRecapPlacesMap(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { bundledLandRings() })
        let image = try #require(renderRecapPageImage(page: PlacesPage(places: places, map: map), tuning: .standard))
        let mapFrame = PlacesPage.mapFrame(size: CGSize(width: image.width, height: image.height))
        let frame = map.frames[0]
        let mark = try #require(frame.marks.first)
        let pixel = try #require(
            rgbaPixel(
                image: image,
                x: Int(mapFrame.minX + (frame.rect.minX + mark.center.x * frame.rect.width) * mapFrame.width),
                y: Int(mapFrame.minY + (frame.rect.minY + mark.center.y * frame.rect.height) * mapFrame.height)
            )
        )
        // 黄緑 (0xC6F432) に近い。ページの地の薄い紫 (0xC4A8FF) と、地図の地の黒 (0x0B0B0B) とは、緑と青の値で見分けられる
        #expect(pixel.green > 200)
        #expect(pixel.blue < 120)
    }

    /// image の (x, y) のピクセルの赤・緑・青 (0〜255)。範囲の外なら nil
    private func rgbaPixel(image: CGImage, x: Int, y: Int) -> (red: Int, green: Int, blue: Int)? {
        guard (0..<image.width).contains(x), (0..<image.height).contains(y) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4)
        guard
            let context = CGContext(
                data: &bytes,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }
}

/// 陸地の形を読んだ回数。読む処理は別のタスクから呼ばれうるため Mutex で守る
private final class LoadCounter: Sendable {
    /// 読んだ回数
    let count = Mutex(0)
}
