import Foundation
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 行った場所を選ぶ処理と地名を付ける処理 (monthlyPlaces・namedRecapPlaces・loadRecapPlaces・RoundedCoordinate・recapPlaceCount) のテスト
struct RecapPlacesTests {
    /// 鎌倉駅の近く
    private let kamakura = PhotoCoordinate(latitude: 35.31912, longitude: 139.55045)
    /// 鎌倉駅から約 3 km (鶴岡八幡宮の先)
    private let nearKamakura = PhotoCoordinate(latitude: 35.33500, longitude: 139.57500)
    /// 京都駅の近く (鎌倉から約 340 km)
    private let kyoto = PhotoCoordinate(latitude: 34.98583, longitude: 135.75878)
    /// 台北駅の近く
    private let taipei = PhotoCoordinate(latitude: 25.04776, longitude: 121.51706)

    /// 2026 年 month 月 day 日 hour 時 (東京の時刻) に撮った、location の位置の写真
    private func photo(_ identifier: String, month: Int, day: Int, hour: Int = 12, location: PhotoCoordinate?, isScreenshot: Bool = false) -> LibraryPhoto {
        LibraryPhoto(
            localIdentifier: identifier,
            creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!,
            isFavorite: false,
            isScreenshot: isScreenshot,
            location: location
        )
    }

    /// 同じ月の近い写真 (約 3 km) は 1 つの場所にまとまり、遠い写真は別の場所になる。月の中は写真の多い場所から並ぶ
    @Test func nearPhotosInSameMonthAreMerged() {
        #expect(
            monthlyPlaces(
                photos: [
                    photo("a", month: 1, day: 1, location: kyoto),
                    photo("b", month: 1, day: 2, location: kamakura),
                    photo("c", month: 1, day: 3, location: nearKamakura),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 20
            ) == [MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 2), MonthlyPlace(month: 1, coordinate: kyoto, photoCount: 1)])
    }

    /// 同じ場所とみなす距離より離れた写真はまとめない (距離を 1 km にすると、約 3 km 離れた 2 枚は別の場所になる)
    @Test func photosFartherThanDistanceAreNotMerged() {
        #expect(
            monthlyPlaces(
                photos: [photo("b", month: 1, day: 2, location: kamakura), photo("c", month: 1, day: 3, location: nearKamakura)],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 1
            ).map(\.coordinate) == [kamakura, nearKamakura])
    }

    /// 別の月の写真は、同じ位置でもまとめない。月の順に並ぶ
    @Test func photosInDifferentMonthsAreSeparate() {
        #expect(
            monthlyPlaces(
                photos: [photo("b", month: 3, day: 2, location: kamakura), photo("a", month: 1, day: 2, location: kamakura)],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 20
            ).map(\.month) == [1, 3])
    }

    /// 1 か月に出す場所は placesPerMonth まで (写真の多い場所が残る)。0 以下なら空
    @Test func placesPerMonthLimitsPlaces() {
        let photos = [
            photo("a", month: 8, day: 1, location: taipei),
            photo("b", month: 8, day: 2, location: kyoto),
            photo("c", month: 8, day: 3, location: kyoto),
            photo("d", month: 8, day: 4, location: kamakura),
            photo("e", month: 8, day: 5, location: kamakura),
            photo("f", month: 8, day: 6, location: kamakura),
        ]
        #expect(
            monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20).map(\.coordinate) == [kamakura, kyoto]
        )
        #expect(monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 0, samePlaceDistanceKilometers: 20).isEmpty)
    }

    /// 写真の枚数が同じ場所は、先に撮った写真で始まった場所が先。photos の並び順によらず同じ結果になる
    @Test func tieBreakIsByFirstPhotoAndIndependentOfInputOrder() {
        let photos = [
            photo("a", month: 8, day: 1, location: taipei),
            photo("b", month: 8, day: 2, location: kyoto),
        ]
        let places = monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20)
        #expect(places.map(\.coordinate) == [taipei, kyoto])
        #expect(monthlyPlaces(photos: photos.reversed(), year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20) == places)
    }

    /// 位置情報の無い写真・スクリーンショット・ほかの年の写真は数えない
    @Test func photosWithoutLocationScreenshotsAndOtherYearsAreNotCounted() {
        #expect(
            monthlyPlaces(
                photos: [
                    photo("a", month: 1, day: 1, location: nil),
                    photo("b", month: 1, day: 2, location: kyoto, isScreenshot: true),
                    photo("c", month: 1, day: 3, location: kamakura),
                    LibraryPhoto(
                        localIdentifier: "lastYear",
                        creationDate: tokyoCalendar.date(from: DateComponents(year: 2025, month: 1, day: 3, hour: 12))!,
                        isFavorite: false,
                        isScreenshot: false,
                        location: taipei
                    ),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 20
            ) == [MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 1)])
    }

    /// 位置情報のある写真が 1 枚も無ければ空で、地名を求めない
    @Test func noLocatedPhotosGiveNoPlacesWithoutAskingNames() async {
        let recorder = PlaceNameRecorder()
        #expect(
            await loadRecapPlaces(
                photos: [photo("a", month: 1, day: 1, location: nil)],
                year: 2026,
                calendar: tokyoCalendar,
                tuning: .standard,
                placeName: recorder.placeName(names: [:])
            ).isEmpty)
        #expect(recorder.requestedCoordinates.isEmpty)
    }

    /// 地名を求める処理に渡るのは、調整する値の桁に丸めた座標だけで、同じ丸めた座標は月をまたいでも 1 回しか渡らない
    @Test func placeNameReceivesOnlyRoundedCoordinatesOnce() async {
        let recorder = PlaceNameRecorder()
        var tuning = RecapTuning.standard
        tuning.coordinateDecimalDigits = 2
        #expect(
            await loadRecapPlaces(
                photos: [
                    photo("a", month: 1, day: 1, location: kamakura),
                    photo("b", month: 3, day: 1, location: kamakura),
                    photo("c", month: 3, day: 2, location: kyoto),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                tuning: tuning,
                placeName: recorder.placeName(names: [
                    RoundedCoordinate(coordinate: kamakura, decimalDigits: 2): "鎌倉市",
                    RoundedCoordinate(coordinate: kyoto, decimalDigits: 2): "京都市",
                ])
            ) == [RecapPlace(month: 1, name: "鎌倉市"), RecapPlace(month: 3, name: "鎌倉市"), RecapPlace(month: 3, name: "京都市")])
        let requested = recorder.requestedCoordinates
        #expect(requested.count == 2)
        #expect(requested.allSatisfy { $0.decimalDigits == 2 })
        // 35.31912 → 35.32、139.55045 → 139.55 (渡った値が丸めていない座標でないこと)
        #expect(requested.first?.latitude == 35.32)
        #expect(requested.first?.longitude == 139.55)
    }

    /// 地名が返らない場所 (nil・空) は出さず、得られた地名だけを返す
    @Test func placesWithoutNamesAreLeftOut() async {
        #expect(
            await namedRecapPlaces(
                monthlyPlaces: [
                    MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 3),
                    MonthlyPlace(month: 1, coordinate: kyoto, photoCount: 2),
                    MonthlyPlace(month: 8, coordinate: taipei, photoCount: 1),
                ],
                coordinateDecimalDigits: 2,
                placeName: PlaceNameRecorder().placeName(names: [RoundedCoordinate(coordinate: kyoto, decimalDigits: 2): "京都市", RoundedCoordinate(coordinate: taipei, decimalDigits: 2): ""])
            ) == [RecapPlace(month: 1, name: "京都市")])
    }

    /// 地名が 1 つも得られない時は空 (ページを出さない)
    @Test func noNamesGiveNoPlaces() async {
        #expect(
            await namedRecapPlaces(
                monthlyPlaces: [MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 3)],
                coordinateDecimalDigits: 2,
                placeName: PlaceNameRecorder().placeName(names: [:])
            ).isEmpty)
    }

    /// 同じ月の 2 つの場所が同じ地名になった時は、同じ月に 1 つだけ出す。別の月なら両方に出す
    @Test func sameNameInSameMonthIsShownOnce() async {
        #expect(
            await namedRecapPlaces(
                monthlyPlaces: [
                    MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 3),
                    MonthlyPlace(month: 1, coordinate: nearKamakura, photoCount: 2),
                    MonthlyPlace(month: 2, coordinate: nearKamakura, photoCount: 2),
                ],
                coordinateDecimalDigits: 2,
                placeName: { _ in "鎌倉市" }
            ) == [RecapPlace(month: 1, name: "鎌倉市"), RecapPlace(month: 2, name: "鎌倉市")])
    }

    /// 丸めは小数点以下の桁のいちばん近い値へ (負の座標も)。桁は 0〜6 に収める
    @Test func roundedCoordinateRoundsToDigits() {
        let rounded = RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 53.2216, longitude: -4.2094), decimalDigits: 2)
        #expect(rounded.latitude == 53.22)
        #expect(rounded.longitude == -4.21)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: 0).latitude == 35)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: -3).decimalDigits == 0)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: 20).decimalDigits == RoundedCoordinate.maximumDecimalDigits)
        // 丸めて同じ値になる座標は同じものとして扱う
        #expect(
            RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 35.3191, longitude: 139.5504), decimalDigits: 2)
                == RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 35.3249, longitude: 139.5451), decimalDigits: 2)
        )
    }

    /// 2 点の間の距離 (鎌倉から京都まで約 340 km。同じ点は 0)
    @Test func distanceBetweenCoordinates() {
        #expect(abs(distanceKilometers(from: kamakura, to: kyoto) - 340) < 15)
        #expect(distanceKilometers(from: kamakura, to: kamakura) == 0)
    }

    /// 見出しで数える場所の数は、月が違っても同じ地名を 1 つと数える
    @Test func placeCountCountsDistinctNames() {
        #expect(recapPlaceCount(places: [RecapPlace(month: 1, name: "鎌倉市"), RecapPlace(month: 3, name: "鎌倉市"), RecapPlace(month: 3, name: "京都市")]) == 2)
    }

    /// 見本の写真ライブラリと見本の地名から、モックの 6 か所と、いちばん多い 24 か所が出る。位置情報の無い組では出ない
    @Test func samplePlaceSetsGiveExpectedPlaces() async {
        /// 見本の写真ライブラリに placeSet の位置を付け、placeSet の見本の地名で求めた行った場所
        func places(placeSet: SampleRecapPlaceSet) async -> [RecapPlace] {
            await loadRecapPlaces(
                photos: await SampleRecapPhotoLibrary(placeSet: placeSet).photos(year: 2026, calendar: tokyoCalendar),
                year: 2026,
                calendar: tokyoCalendar,
                tuning: .standard
            ) { sampleRecapPlaceName(coordinate: $0, placeSet: placeSet) }
        }
        #expect(await places(placeSet: .mock).map(\.name) == ["鎌倉市", "金沢市", "札幌市", "台北市", "那覇市", "京都市"])
        #expect(await places(placeSet: .maximum).count == 24)
        #expect(await places(placeSet: .noLocation).isEmpty)
    }
}

/// 地名を求める処理の見本。通信せず、決めた地名を返し、渡された座標を記録する
private final class PlaceNameRecorder: Sendable {
    /// 渡された座標 (渡された順)。地名を求める処理は別のタスクから呼ばれうるため Mutex で守る
    private let coordinates = Mutex<[RoundedCoordinate]>([])

    /// 渡された座標 (渡された順)
    var requestedCoordinates: [RoundedCoordinate] {
        coordinates.withLock { $0 }
    }

    /// names に載っている座標にはその地名を、載っていない座標には nil を返す、地名を求める処理
    func placeName(names: [RoundedCoordinate: String]) -> @Sendable (RoundedCoordinate) async -> String? {
        { coordinate in
            self.coordinates.withLock { $0.append(coordinate) }
            return names[coordinate]
        }
    }
}
