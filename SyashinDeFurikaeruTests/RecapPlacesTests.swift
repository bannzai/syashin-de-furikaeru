import CoreGraphics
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
    /// 藤沢駅の近く (鎌倉駅から約 6 km。小数点以下 1 桁に丸めると鎌倉と経度が違う)
    private let fujisawa = PhotoCoordinate(latitude: 35.33893, longitude: 139.48748)

    /// 2026 年 month 月 day 日 hour 時 (東京の時刻) に撮った、location の位置の写真。
    /// hour の既定の 12: 日付が変わる境目から離れた時刻で、どの暦でも同じ日に数えるため。isScreenshot の既定の false: 多くのテストが数える側の写真を使うため
    private func photo(identifier: String, month: Int, day: Int, hour: Int = 12, location: PhotoCoordinate?, isScreenshot: Bool = false) -> LibraryPhoto {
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
                    photo(identifier: "a", month: 1, day: 1, location: kyoto),
                    photo(identifier: "b", month: 1, day: 2, location: kamakura),
                    photo(identifier: "c", month: 1, day: 3, location: nearKamakura),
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
                photos: [photo(identifier: "b", month: 1, day: 2, location: kamakura), photo(identifier: "c", month: 1, day: 3, location: nearKamakura)],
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
                photos: [photo(identifier: "b", month: 3, day: 2, location: kamakura), photo(identifier: "a", month: 1, day: 2, location: kamakura)],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 20
            ).map(\.month) == [1, 3])
    }

    /// 1 か月に出す場所は placesPerMonth まで (写真の多い場所が残る)。0 以下なら空
    @Test func placesPerMonthLimitsPlaces() {
        let photos = [
            photo(identifier: "a", month: 8, day: 1, location: taipei),
            photo(identifier: "b", month: 8, day: 2, location: kyoto),
            photo(identifier: "c", month: 8, day: 3, location: kyoto),
            photo(identifier: "d", month: 8, day: 4, location: kamakura),
            photo(identifier: "e", month: 8, day: 5, location: kamakura),
            photo(identifier: "f", month: 8, day: 6, location: kamakura),
        ]
        #expect(
            monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20).map(\.coordinate) == [kamakura, kyoto]
        )
        #expect(monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 0, samePlaceDistanceKilometers: 20).isEmpty)
    }

    /// 写真の枚数が同じ場所は、先に撮った写真で始まった場所が先。photos の並び順によらず同じ結果になる
    @Test func tieBreakIsByFirstPhotoAndIndependentOfInputOrder() {
        let photos = [
            photo(identifier: "a", month: 8, day: 1, location: taipei),
            photo(identifier: "b", month: 8, day: 2, location: kyoto),
        ]
        let places = monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20)
        #expect(places.map(\.coordinate) == [taipei, kyoto])
        #expect(monthlyPlaces(photos: photos.reversed(), year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20) == places)
    }

    /// 撮った日時が同じ写真は識別子の順に見るため、渡す順を入れ替えても、写真の数が同じ場所の並び (先に始まった場所が先) は変わらない
    @Test func photosTakenAtSameTimeAreOrderedByIdentifier() {
        let photos = [
            photo(identifier: "a", month: 8, day: 1, location: kyoto),
            photo(identifier: "b", month: 8, day: 1, location: taipei),
        ]
        #expect(monthlyPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20).map(\.coordinate) == [kyoto, taipei])
        #expect(monthlyPlaces(photos: photos.reversed(), year: 2026, calendar: tokyoCalendar, placesPerMonth: 2, samePlaceDistanceKilometers: 20).map(\.coordinate) == [kyoto, taipei])
    }

    /// 同じ場所とみなす距離が 0 (開発者メニューで入れられる下限) の時は、座標がまったく同じ写真だけが 1 つの場所にまとまる
    @Test func zeroDistanceMergesOnlySameCoordinates() {
        #expect(
            monthlyPlaces(
                photos: [
                    photo(identifier: "a", month: 1, day: 1, location: kamakura),
                    photo(identifier: "b", month: 1, day: 2, location: kamakura),
                    photo(identifier: "c", month: 1, day: 3, location: PhotoCoordinate(latitude: kamakura.latitude + 0.001, longitude: kamakura.longitude)),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                placesPerMonth: 5,
                samePlaceDistanceKilometers: 0
            ) == [
                MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 2),
                MonthlyPlace(month: 1, coordinate: PhotoCoordinate(latitude: kamakura.latitude + 0.001, longitude: kamakura.longitude), photoCount: 1),
            ])
    }

    /// 位置情報の無い写真・スクリーンショット・ほかの年の写真は数えない
    @Test func photosWithoutLocationScreenshotsAndOtherYearsAreNotCounted() {
        #expect(
            monthlyPlaces(
                photos: [
                    photo(identifier: "a", month: 1, day: 1, location: nil),
                    photo(identifier: "b", month: 1, day: 2, location: kyoto, isScreenshot: true),
                    photo(identifier: "c", month: 1, day: 3, location: kamakura),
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
                photos: [photo(identifier: "a", month: 1, day: 1, location: nil)],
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
                    photo(identifier: "a", month: 1, day: 1, location: kamakura),
                    photo(identifier: "b", month: 3, day: 1, location: kamakura),
                    photo(identifier: "c", month: 3, day: 2, location: kyoto),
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

    /// 調整する値の 3 つ (月ごとの場所の数・同じ場所とみなす距離・丸める桁) が、場所の選び方と地名を求める処理に渡る座標に効く。
    /// 既定 (2 か所・20 km・2 桁) なら鎌倉の 3 枚と京都の 2 か所を 2 桁で求めるが、1 か所・1 km・1 桁なら藤沢の 2 枚の 1 か所だけを 1 桁で求める
    @Test func tuningValuesChangePlacesAndRequestedCoordinates() async {
        let recorder = PlaceNameRecorder()
        var tuning = RecapTuning.standard
        tuning.placesPerMonth = 1
        tuning.samePlaceDistanceKilometers = 1
        tuning.coordinateDecimalDigits = 1
        #expect(
            await loadRecapPlaces(
                photos: [
                    photo(identifier: "a", month: 1, day: 1, location: kamakura),
                    photo(identifier: "b", month: 1, day: 2, location: fujisawa),
                    photo(identifier: "c", month: 1, day: 3, location: fujisawa),
                    photo(identifier: "d", month: 1, day: 4, location: kyoto),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                tuning: tuning,
                placeName: recorder.placeName(names: [RoundedCoordinate(coordinate: fujisawa, decimalDigits: 1): "藤沢市"])
            ) == [RecapPlace(month: 1, name: "藤沢市")])
        #expect(recorder.requestedCoordinates == [RoundedCoordinate(coordinate: fujisawa, decimalDigits: 1)])
        // 35.33893 → 35.3、139.48748 → 139.5 (1 桁に丸めた値が渡る)
        #expect(recorder.requestedCoordinates.first?.latitude == 35.3)
        #expect(recorder.requestedCoordinates.first?.longitude == 139.5)
    }

    /// 地名が返らなかった (nil) 丸めた座標も、別の月で求め直さない (通信できない時に同じ座標を何度も送らないため)
    @Test func coordinateWithoutNameIsNotRequestedAgain() async {
        let recorder = PlaceNameRecorder()
        #expect(
            await namedRecapPlaces(
                monthlyPlaces: [MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 3), MonthlyPlace(month: 2, coordinate: kamakura, photoCount: 1)],
                coordinateDecimalDigits: 2,
                placeName: recorder.placeName(names: [:])
            ).isEmpty)
        #expect(recorder.requestedCoordinates.count == 1)
    }

    /// 呼んだタスクが取り消された後は、まだ問い合わせていない座標を問い合わせず、それまでに付けた行だけを返す
    @Test func stopsRequestingPlaceNamesAfterCancellation() async {
        let recorder = PlaceNameRecorder()
        let lookup = recorder.placeName(names: [RoundedCoordinate(coordinate: kamakura, decimalDigits: 2): "鎌倉市", RoundedCoordinate(coordinate: kyoto, decimalDigits: 2): "京都市"])
        #expect(
            (await Task {
                await namedRecapPlaces(
                    monthlyPlaces: [MonthlyPlace(month: 1, coordinate: kamakura, photoCount: 3), MonthlyPlace(month: 2, coordinate: kyoto, photoCount: 1)],
                    coordinateDecimalDigits: 2,
                    placeName: { coordinate in
                        withUnsafeCurrentTask { $0?.cancel() }
                        return await lookup(coordinate)
                    }
                )
            }.value).map(\.month) == [1]
        )
        #expect(recorder.requestedCoordinates == [RoundedCoordinate(coordinate: kamakura, decimalDigits: 2)])
    }

    /// アプリが動いている間は、求められた地名を覚えて、振り返りを開き直しても同じ座標を問い合わせ直さない
    @Test func placeNameMemoryDoesNotRequestKnownNameAgain() async {
        let recorder = PlaceNameRecorder()
        let memory = PlaceNameMemory()
        let rounded = RoundedCoordinate(coordinate: kamakura, decimalDigits: 2)
        let lookup = recorder.placeName(names: [rounded: "鎌倉市"])
        #expect(await memory.name(coordinate: rounded, lookup: lookup) == "鎌倉市")
        #expect(await memory.name(coordinate: rounded, lookup: lookup) == "鎌倉市")
        #expect(recorder.requestedCoordinates == [rounded])
    }

    /// 求められなかった (nil か空の) 地名は覚えず、次に開いた時に問い合わせ直す (通信できなかった座標の地名を、通信できるようになった後に出すため)
    @Test func placeNameMemoryRequestsAgainAfterMissingName() async {
        let recorder = PlaceNameRecorder()
        let memory = PlaceNameMemory()
        let rounded = RoundedCoordinate(coordinate: kamakura, decimalDigits: 2)
        #expect(await memory.name(coordinate: rounded, lookup: recorder.placeName(names: [:])) == nil)
        #expect(await memory.name(coordinate: rounded, lookup: recorder.placeName(names: [rounded: ""])) == nil)
        #expect(await memory.name(coordinate: rounded, lookup: recorder.placeName(names: [rounded: "鎌倉市"])) == "鎌倉市")
        #expect(recorder.requestedCoordinates == [rounded, rounded, rounded])
    }

    /// 開発者メニューの見本の RecapSources は、選んだ位置の組を写真ライブラリと地名の両方に使う
    @Test func sampleSourcesUseSelectedPlaceSet() async {
        /// placeSet で作った見本の RecapSources の写真ライブラリと地名で求めた行った場所
        func places(placeSet: SampleRecapPlaceSet) async -> [RecapPlace] {
            let sources = sampleRecapSources(photoCount: sampleRecapDefaultPhotoCount, placeSet: placeSet, unavailableReason: nil, generation: 0, rejectsSaving: false, refusesFirstPhoto: false)
            return await loadRecapPlaces(
                photos: await sources.library.photos(year: 2026, calendar: tokyoCalendar),
                year: 2026,
                calendar: tokyoCalendar,
                tuning: .standard,
                placeName: sources.placeName
            )
        }
        #expect(await places(placeSet: .maximum).count == 24)
        #expect(await places(placeSet: .noLocation).isEmpty)
    }

    /// 行が少ない時はモックの大きさの行にし、多い時 (24 か所) は全部の行が見出しと右下の四角の間に収まる高さに縮める
    @Test func placesPageRowsFitBetweenHeadingAndPanel() {
        // 402 × 874: iPhone 17 の画面 (ポイント)
        let size = CGSize(width: 402, height: 874)
        let mockRowHeight = recapScaled(mockPoints: 52, size: size) * 1.08
        #expect(PlacesPage.rowHeight(rowCount: 6, size: size, hasMap: false) == mockRowHeight)
        #expect(PlacesPage.rowHeight(rowCount: 24, size: size, hasMap: false) < mockRowHeight)
        #expect(PlacesPage.rowHeight(rowCount: 24, size: size, hasMap: false) * 24 <= PlacesPage.rowsBottom(size: size) - PlacesPage.rowsTop(size: size) + 0.001)
        #expect(PlacesPage.rowsTop(size: size) < PlacesPage.rowsBottom(size: size))
        // 地図が無い時は地図を足す前のページと同じで、列を分けない
        #expect(PlacesPage.columnCount(rowCount: 24, size: size, hasMap: false) == 1)
        #expect(PlacesPage.rowsTop(size: size, hasMap: false) == PlacesPage.rowsTop(size: size))
        // 右下の四角を傾けた時のいちばん上の端 (frame の中心から、傾けた四角の外接する四角の高さの半分だけ上) より、行の下の端が上にある
        let panel = PlacesPage(places: [], map: nil).heroElements(elapsedSeconds: 0, tuning: .standard)[0]
        let radians = abs(panel.rotationDegrees) * .pi / 180
        #expect(
            PlacesPage.rowsBottom(size: size)
                <= panel.frame.midY * size.height
                - (panel.frame.width * size.width * sin(radians) + panel.frame.height * size.height * cos(radians)) / 2
        )
    }

    /// 地図があり場所がいちばん多い 24 か所の時 (3 列) も、見本の地名 (19 文字の Rancho Palos Verdes・20 文字の Llanfairpwllgwyngyll を含む) はどれも地名の幅に収まる大きさで描かれる (issue #112)。
    /// 幅に収まらない地名だけが行の高さに合わせた大きさより小さくなり、短い地名は行の高さに合わせた大きさのまま。
    /// iPhone 17 の画面 (402 × 874 ポイント) と共有の画像 (RecapTuning.standard の 1080 × 1920) の両方で確かめる
    @MainActor @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: RecapTuning.standard.exportPixelWidth, height: RecapTuning.standard.exportPixelHeight)])
    func longPlaceNamesFitInThreeColumns(size: CGSize) throws {
        registerRecapFonts()
        let names = SampleRecapPlaceSet.maximum.places.map(\.name)
        #expect(names.count == 24)
        #expect(PlacesPage.columnCount(rowCount: names.count, size: size, hasMap: true) == 3)
        let nameWidth = PlacesPage.nameWidth(rowCount: names.count, size: size, hasMap: true)
        if size.width == 402 {
            // 70.6: issue #112 が省略の条件に挙げた、402 × 874 の画面・24 か所の時の地名の幅
            #expect(abs(nameWidth - 70.6) < 0.1)
        }
        let rowFontSize = PlacesPage.rowFontSize(rowCount: names.count, size: size, hasMap: true)
        for name in names {
            let fontSize = PlacesPage.placeNameFontSize(name: name, rowCount: names.count, size: size, hasMap: true)
            let drawnWidth = recapTextWidth(text: name, font: .zenKakuGothicNewBlack, size: fontSize, kerning: 0)
            // 書体を登録できず幅が 0 になった時に、幅に収まったと見なさないため
            #expect(drawnWidth > 0)
            #expect(drawnWidth <= nameWidth, "\(name): \(drawnWidth) > \(nameWidth)")
            if recapTextWidth(text: name, font: .zenKakuGothicNewBlack, size: rowFontSize, kerning: 0) <= nameWidth {
                #expect(fontSize == rowFontSize, "\(name)")
            } else {
                // 0.95: 必要以上に小さくしていないことを確かめる下限。recapFittingFontSize が端数のために残す余り (2%) より広く取った値
                #expect(drawnWidth >= nameWidth * 0.95, "\(name): \(drawnWidth) < \(nameWidth) * 0.95")
            }
        }
        // 2 文字の地名 (京都) は縮めず、長い英語の地名 (Rancho Palos Verdes) は縮める
        #expect(PlacesPage.placeNameFontSize(name: "京都", rowCount: names.count, size: size, hasMap: true) == rowFontSize)
        #expect(PlacesPage.placeNameFontSize(name: "Rancho Palos Verdes", rowCount: names.count, size: size, hasMap: true) < rowFontSize)
    }

    /// 地図が無い 1 列のページでも、列の幅に収まらない長い地名は、地名の幅に収まる大きさまで小さくなる
    @MainActor @Test func longPlaceNameFitsWithoutMap() {
        registerRecapFonts()
        // iPhone 17 の画面
        let size = CGSize(width: 402, height: 874)
        let fontSize = PlacesPage.placeNameFontSize(name: "Llanfairpwllgwyngyll", rowCount: 1, size: size, hasMap: false)
        let drawnWidth = recapTextWidth(text: "Llanfairpwllgwyngyll", font: .zenKakuGothicNewBlack, size: fontSize, kerning: 0)
        #expect(drawnWidth > 0)
        #expect(drawnWidth <= PlacesPage.nameWidth(rowCount: 1, size: size, hasMap: false))
        // 0.95: 必要以上に小さくしていないことを確かめる下限。recapFittingFontSize が端数のために残す余り (2%) より広く取った値
        #expect(drawnWidth >= PlacesPage.nameWidth(rowCount: 1, size: size, hasMap: false) * 0.95)
        #expect(fontSize < PlacesPage.rowFontSize(rowCount: 1, size: size, hasMap: false))
    }

    /// 24 か所・3 列のページに描かれた長い地名は、最後の文字まで出る (issue #112)。
    /// 最後の 1 文字だけが違い、幅が同じ (= 文字の大きさも同じ) 2 つの地名のページを、iPhone 17 の画面の大きさ (402 × 874) で描いて比べる。末尾が「…」に省略されると、違う文字が描かれず 2 枚は同じ絵になる
    @MainActor @Test func placesPageDrawsLongPlaceNameToLastCharacter() throws {
        registerRecapFonts()
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = 402
        tuning.exportPixelHeight = 874
        /// 24 行とも name のページの画素
        func pagePixels(name: String) throws -> Data {
            try #require(
                renderRecapPageImage(
                    page: PlacesPage(places: (0..<24).map { RecapPlace(month: $0 / 2 + 1, name: name) }, map: RecapPlacesMap(frames: [])),
                    tuning: tuning
                )?
                .dataProvider?.data
            ) as Data
        }
        // 文字の大きさの違いを、最後の文字の違いと見なさないため。この書体の n と h は幅が同じ
        #expect(
            PlacesPage.placeNameFontSize(name: "Rancho Palos Verden", rowCount: 24, size: CGSize(width: 402, height: 874), hasMap: true)
                == PlacesPage.placeNameFontSize(name: "Rancho Palos Verdeh", rowCount: 24, size: CGSize(width: 402, height: 874), hasMap: true)
        )
        let pixels = try pagePixels(name: "Rancho Palos Verden")
        // 同じ地名なら同じ絵になる (描くたびに変わる絵の違いを、地名の違いと見なさないため)
        #expect(try pagePixels(name: "Rancho Palos Verden") == pixels)
        #expect(try pagePixels(name: "Rancho Palos Verdeh") != pixels)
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

    /// 丸めは小数点以下の桁のいちばん近い値へ (負の座標も)。桁は 0〜2 (約 1 km) に収め、それより細かい桁を求めても約 1 km に丸める
    @Test func roundedCoordinateRoundsToDigits() {
        let rounded = RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 53.2216, longitude: -4.2094), decimalDigits: 2)
        #expect(rounded.latitude == 53.22)
        #expect(rounded.longitude == -4.21)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: 0).latitude == 35)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: -3).decimalDigits == 0)
        #expect(RoundedCoordinate(coordinate: kamakura, decimalDigits: 20).decimalDigits == 2)
        let finerThanOneKilometer = RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 53.2216, longitude: -4.2094), decimalDigits: 3)
        #expect(finerThanOneKilometer.latitude == 53.22)
        #expect(finerThanOneKilometer.longitude == -4.21)
        // 丸めて同じ値になる座標は同じものとして扱う
        #expect(
            RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 35.3191, longitude: 139.5504), decimalDigits: 2)
                == RoundedCoordinate(coordinate: PhotoCoordinate(latitude: 35.3249, longitude: 139.5451), decimalDigits: 2)
        )
    }

    /// 2 点の間の距離 (鎌倉から京都まで約 340 km。同じ点は 0)
    @Test func distanceBetweenCoordinates() {
        #expect(abs(distanceKilometers(origin: kamakura, destination: kyoto) - 340) < 15)
        #expect(distanceKilometers(origin: kamakura, destination: kamakura) == 0)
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

    /// 地図がある時は、地図が見出しの下・地名の行の上にあり、ページの中身の幅に収まって左右の真ん中に置かれる。iPhone 17 の画面と共有の画像 (9:16) の両方で見る
    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 1080, height: 1920)])
    func placesMapSitsBetweenHeadingAndRows(size: CGSize) {
        let mapFrame = PlacesPage.mapFrame(size: size)
        #expect(mapFrame.minY >= size.height * (PlacesPage.headingTop + PlacesPage.headingHeight))
        #expect(mapFrame.minX >= size.width * recapPageSideInset - 0.001)
        #expect(mapFrame.maxX <= size.width * (recapPageSideInset + recapPageContentWidth) + 0.001)
        #expect(abs(mapFrame.width / mapFrame.height - recapPlacesMapAspectRatio) < 0.001)
        #expect(abs(mapFrame.midX - size.width / 2) < 0.001)
        #expect(PlacesPage.rowsTop(size: size, hasMap: true) > mapFrame.maxY)
        #expect(PlacesPage.rowsTop(size: size, hasMap: true) < PlacesPage.rowsBottom(size: size))
    }

    /// 地図がある時の地名の行: 6 行なら 1 列、24 行なら列を分け、どちらも全部の行が地図の下から右下の四角の上までに収まり、
    /// 1 行の高さは列を分けたことで、1 列に詰めた時より高い (地名が小さくなりすぎない)
    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 1080, height: 1920)])
    func placesRowsWithMapSplitIntoColumns(size: CGSize) {
        let height = PlacesPage.rowsBottom(size: size) - PlacesPage.rowsTop(size: size, hasMap: true)
        #expect(PlacesPage.columnCount(rowCount: 1, size: size, hasMap: true) == 1)
        let columnCount = PlacesPage.columnCount(rowCount: 24, size: size, hasMap: true)
        #expect(columnCount > 1)
        #expect(columnCount <= 3)
        let rowHeight = PlacesPage.rowHeight(rowCount: 24, size: size, hasMap: true)
        #expect(rowHeight * Double((24 + columnCount - 1) / columnCount) <= height + 0.001)
        #expect(rowHeight > height / 24)
        for rowCount in [1, 6] {
            let columnCount = PlacesPage.columnCount(rowCount: rowCount, size: size, hasMap: true)
            #expect(PlacesPage.rowHeight(rowCount: rowCount, size: size, hasMap: true) * Double((rowCount + columnCount - 1) / columnCount) <= height + 0.001)
        }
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
