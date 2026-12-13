import CoreGraphics
import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 見本の振り返り (見本の写真ライブラリ・見本の評価・同梱した見本の写真) の全部のページを、iPhone 17 の画面の大きさ (402 × 874 ポイントの 3 倍) の PNG に書き出すテスト。
/// 書き出した画像は CI (ci-test.yml) が artifact に上げ、見た目をモックと見比べるのに使う。
/// simtunnel の simulator では、振り返りの画面が動き続けるため WebDriverAgent のスクリーンショットが待ちきれず撮れなかった (issue #34 の検証の記録)
@MainActor
struct RecapPageSnapshotTests {
    /// 1 枚・3,482 枚・123,456 枚の見本で、どのページも書き出せる。書き出し先は一時フォルダの recap-page-snapshots
    @Test(arguments: [1, 3_482, 123_456])
    func writesEverySamplePage(photoCount: Int) async throws {
        registerRecapFonts()
        let pages = try await sampleRecapPages(photoCount: photoCount, rewriteEvaluation: { $0 }, yearCommentText: sampleRecapYearComment, placeName: { $0 })
        var tuning = RecapTuning.standard
        // 1206 × 2622: iPhone 17 の画面 (402 × 874 ポイント) を 3 倍のピクセルにした大きさ。simtunnel の simulator と同じ機種
        tuning.exportPixelWidth = 1206
        tuning.exportPixelHeight = 2622
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // 3 (ページ 1・2・行った場所) + 一緒に写った人 + 写真のある月の数 (月ごとのハイライト) + 3 (12 選・まとめ・共有)。
        // 1 枚の時は 1 か月 (8 月。行った場所は台北市の 1 つ。写真が 1 枚で、人として数える最少の枚数に届かないため人のページは出ない)、ほかは 12 か月
        #expect(pages.count == (photoCount == 1 ? 7 : 19))
        for (index, page) in pages.enumerated() {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(page: page, tuning: tuning, directory: directory, fileName: String(format: "recap-page-%06d-%02d.png", photoCount, index + 1)).path()
                )
            )
        }
    }

    /// 行った場所のページを、地図つきで、見本の場所の組 (1 つの街・国内・海外を含むモック・いちばん多い 24 か所・小さい枠より地域が多い世界の 6 地域) ごとに、
    /// iPhone 17 の画面の大きさ (1206 × 2622) と共有の画像の大きさ (RecapTuning.standard の 1080 × 1920) で書き出す。地図と行が画面からはみ出していないかを artifact で見る。
    /// 地図の陸地はアプリに同梱した形 (bundledLandRings) で描くため、書き出した画像は利用者の端末で出る地図と同じ。数え上がりと塗りが終わった後 (countUpSeconds 秒後) の絵にする
    @Test(arguments: [(SampleRecapPlaceSet.singleCity, 1), (.domestic, 6), (.mock, 6), (.maximum, 24), (.worldwide, 6)])
    func writesPlacesPageWithMap(placeSet: SampleRecapPlaceSet, placeCount: Int) async throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let photos = await SampleRecapPhotoLibrary(placeSet: placeSet).photos(year: 2026, calendar: tokyoCalendar)
        let places = await loadRecapPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { sampleRecapPlaceName(coordinate: $0, placeSet: placeSet) }
        let map = try #require(await loadRecapPlacesMap(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { bundledLandRings() })
        #expect(recapPlaceCount(places: places) == placeCount)
        for (pixelWidth, pixelHeight) in [(1206, 2622), (RecapTuning.standard.exportPixelWidth, RecapTuning.standard.exportPixelHeight)] {
            var tuning = RecapTuning.standard
            tuning.exportPixelWidth = pixelWidth
            tuning.exportPixelHeight = pixelHeight
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(
                        page: PlacesPage(places: places, map: map),
                        tuning: tuning,
                        directory: directory,
                        fileName: "recap-page-places-map-\(placeSet)-\(pixelWidth)x\(pixelHeight).png"
                    ).path()
                )
            )
        }
    }

    /// 人のページを、1 人 (人数の調整する値を 1 にした時)・モックの 6 人・既定の人数 (RecapTuning.standard.peopleCount の 8 人) で書き出す。
    /// iPhone 17 の画面の大きさ (1206 × 2622) と共有の画像の大きさ (RecapTuning.standard の 1080 × 1920) で、丸と枚数がページからはみ出さないかを artifact で見る。
    /// 実在の人の写真を同梱しないため、顔は見本の顔 (sampleRecapFaces) で、丸の中は顔の絵 (sampleRecapFaceImage)。8 人の時は顔を切り抜けなかった時の色の丸で描く
    @Test(arguments: [(SampleRecapPeopleSet.mock, 1, true), (.mock, 6, true), (.maximum, 8, false)])
    func writesPeoplePage(peopleSet: SampleRecapPeopleSet, peopleCount: Int, drawsFaces: Bool) async throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let people = await loadRecapPeople(
            photos: await SampleRecapPhotoLibrary().photos(year: 2026, calendar: tokyoCalendar),
            year: 2026,
            calendar: tokyoCalendar,
            tuning: { () -> RecapTuning in
                var tuning = RecapTuning.standard
                tuning.peopleCount = peopleCount
                return tuning
            }(),
            detectFaces: { assetLocalIdentifier, _ in sampleRecapFaces(assetLocalIdentifier: assetLocalIdentifier, peopleSet: peopleSet) },
            loadFaceImage: { drawsFaces ? sampleRecapFaceImage(face: $0) : nil }
        )
        #expect(people.count == peopleCount)
        #expect(people.allSatisfy { ($0.faceImage != nil) == drawsFaces })
        for (pixelWidth, pixelHeight) in [(1206, 2622), (RecapTuning.standard.exportPixelWidth, RecapTuning.standard.exportPixelHeight)] {
            var tuning = RecapTuning.standard
            tuning.exportPixelWidth = pixelWidth
            tuning.exportPixelHeight = pixelHeight
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(
                        page: PeoplePage(people: people),
                        tuning: tuning,
                        directory: directory,
                        fileName: "recap-page-people-\(peopleCount)-\(pixelWidth)x\(pixelHeight).png"
                    ).path()
                )
            )
        }
    }

    /// 人のページの、顔を調べている間 (people が nil) と、調べ終えて誰もいなかった時 (空) を、
    /// iPhone 17 の画面の大きさ (1206 × 2622) と共有の画像の大きさ (RecapTuning.standard の 1080 × 1920) で書き出す。見出しがページからはみ出さないかを artifact で見る
    @Test(arguments: [nil, [RecapPerson]()])
    func writesPeoplePageWithoutPeople(people: [RecapPerson]?) throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (pixelWidth, pixelHeight) in [(1206, 2622), (RecapTuning.standard.exportPixelWidth, RecapTuning.standard.exportPixelHeight)] {
            var tuning = RecapTuning.standard
            tuning.exportPixelWidth = pixelWidth
            tuning.exportPixelHeight = pixelHeight
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(
                        page: PeoplePage(people: people),
                        tuning: tuning,
                        directory: directory,
                        fileName: "recap-page-people-\(people == nil ? "finding" : "none")-\(pixelWidth)x\(pixelHeight).png"
                    ).path()
                )
            )
        }
    }

    /// 人のページの、顔を調べている間 (people が nil) の絵と、調べ終えて誰もいなかった時 (空) の絵は違う (見出しが「顔を探しています」と「顔が見つからなかった」で、調べている間だけ点を描く)
    @Test func peoplePageDrawsFindingAndNoneDifferently() throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots-compare")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(
            try Data(contentsOf: writeRecapPageImage(page: PeoplePage(people: nil), tuning: .standard, directory: directory, fileName: "finding.png"))
                != Data(contentsOf: writeRecapPageImage(page: PeoplePage(people: []), tuning: .standard, directory: directory, fileName: "none.png"))
        )
    }

    /// 月ごとの写真のページを、iPhone 17 の画面の大きさ (1206 × 2622) で、棒の形とタイルの形の動き終わりの絵 (2 枚) と、タイルの形の現れ始めから現れ終わりまでの途中の絵 (6 枚) に書き出す。
    /// 2 つの形を見比べる絵と、タイルが順に現れる動きを PR に載せるコマ送りの絵に使う (振り返りの画面は simtunnel で撮れないため。型の説明を参照)
    @Test func writesMonthlyPhotoCountStylesAndMotion() throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let page = MonthlyPhotoCountPage(year: 2026, monthlyCounts: sampleRecapMonthlyPhotoCounts)
        var tuning = RecapTuning.standard
        // 1206 × 2622: iPhone 17 の画面 (402 × 874 ポイント) を 3 倍のピクセルにした大きさ
        tuning.exportPixelWidth = 1206
        tuning.exportPixelHeight = 2622
        var barsTuning = tuning
        barsTuning.monthlyPhotoCountStyle = .bars
        #expect(FileManager.default.fileExists(atPath: try writeRecapPageImage(page: page, tuning: barsTuning, directory: directory, fileName: "monthly-style-bars.png").path()))
        #expect(FileManager.default.fileExists(atPath: try writeRecapPageImage(page: page, tuning: tuning, directory: directory, fileName: "monthly-style-tiles.png").path()))
        // 0 から数え上がりの秒数までを 5 つに分けた時点 (6 枚)
        for step in 0...5 {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPNG(
                        image: try #require(
                            renderRecapImage(
                                content: RecapFrameView(
                                    pages: [page],
                                    position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: tuning.countUpSeconds * Double(step) / 5),
                                    tuning: tuning,
                                    size: CGSize(width: tuning.exportPixelWidth, height: tuning.exportPixelHeight)
                                ),
                                pixelWidth: tuning.exportPixelWidth,
                                pixelHeight: tuning.exportPixelHeight
                            )
                        ),
                        directory: directory,
                        fileName: "monthly-tiles-motion-\(step).png"
                    ).path()
                )
            )
        }
    }

    /// 月ごとのハイライトのページの賞の札に、モックより長い賞の名前 (2 行) と講評 (2 文で約 80 字) を載せた画像を、
    /// iPhone 17 の画面の大きさ (1206 × 2622) と共有の画像の大きさ (RecapTuning.standard の 1080 × 1920) で書き出す。文字を縮めて全文が札の中に収まっているかを artifact で見る
    @Test func writesMonthlyHighlightWithLongComment() throws {
        registerRecapFonts()
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (pixelWidth, pixelHeight) in [(1206, 2622), (RecapTuning.standard.exportPixelWidth, RecapTuning.standard.exportPixelHeight)] {
            var tuning = RecapTuning.standard
            tuning.exportPixelWidth = pixelWidth
            tuning.exportPixelHeight = pixelHeight
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapPageImage(
                        page: MonthlyHighlightPage(
                            year: 2026,
                            month: 8,
                            highlights: [
                                PhotoEvaluation(
                                    assetLocalIdentifier: "long-comment",
                                    score: 90,
                                    awardTitle: longAwardTitleSample,
                                    comment: longAwardCommentSample,
                                    evaluatedAt: .now,
                                    capturedAt: .now
                                )
                            ],
                            photoImages: [:]
                        ),
                        tuning: tuning,
                        directory: directory,
                        fileName: "recap-page-long-comment-\(pixelWidth)x\(pixelHeight).png"
                    ).path()
                )
            )
        }
    }
}

/// photoCount 枚の見本の振り返り (見本の写真ライブラリ・見本の評価・同梱した見本の写真) の 2026 年の全部のページを、振り返りの画面と同じ順で返す。
/// 見本の評価は rewriteEvaluation で書き換えたもの、審査員の総評は yearCommentText、行った場所の地名は見本の地名を placeName で書き換えたものを出す
@MainActor func sampleRecapPages(
    photoCount: Int,
    rewriteEvaluation: (PhotoEvaluation) -> PhotoEvaluation,
    yearCommentText: String,
    placeName: @escaping @Sendable (String) -> String
) async throws -> [any RecapPage] {
    let photos = await SampleRecapPhotoLibrary(photoCount: photoCount).photos(year: 2026, calendar: tokyoCalendar)
    let evaluations = try sampleRecapEvaluations(photos: photos).map(rewriteEvaluation)
    return recapPages(
        year: 2026,
        photos: photos,
        calendar: tokyoCalendar,
        yearEvaluations: YearEvaluations(
            year: 2026,
            evaluations: evaluations,
            selectedHighlightAssetLocalIdentifiers: nil,
            yearComment: YearComment(
                text: yearCommentText,
                highlightAssetLocalIdentifiers: yearHighlights(evaluations: evaluations, selectedAssetLocalIdentifiers: nil, highlightCount: RecapTuning.standard.highlightCount).map(\.assetLocalIdentifier),
                requestedAt: .now
            )
        ),
        unavailableReason: nil,
        // 600: 書き出す 1206 × 2622 の画像で、写真の場所 (いちばん大きいもので長辺 約 830 ピクセル) が粗く見えすぎない見当で、テストの時間を抑える大きさ
        photoImages: Dictionary(
            uniqueKeysWithValues: try evaluations.map { ($0.assetLocalIdentifier, try sampleRecapPhotoImage(assetLocalIdentifier: $0.assetLocalIdentifier, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: photoCount), longEdgePixels: 600)) }
        ),
        places: await loadRecapPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { sampleRecapPlaceName(coordinate: $0, placeSet: .mock).map(placeName) },
        placesMap: await loadRecapPlacesMap(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { bundledLandRings() },
        people: await loadRecapPeople(
            photos: photos,
            year: 2026,
            calendar: tokyoCalendar,
            tuning: .standard,
            detectFaces: { assetLocalIdentifier, _ in sampleRecapFaces(assetLocalIdentifier: assetLocalIdentifier, peopleSet: .mock) },
            loadFaceImage: { _ in nil }
        ),
        keepsPeoplePage: false,
        tuning: .standard
    )
}
