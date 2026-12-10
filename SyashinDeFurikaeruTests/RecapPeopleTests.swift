import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 一緒に写った人を選ぶ処理 (facePhotoAssetLocalIdentifiers・groupFaces・loadRecapPeople)、顔の向きを揃える処理 (similarityTransform・sfaceInput)、
/// 同梱した顔のモデル (SFaceModel)、顔の切り抜き (faceCropRect)、人のページの並べ方 (peoplePageRows・PeoplePage.circleLayout)、見本の顔 (sampleRecapFaces) のテスト。
/// 実在の人の写真をリポジトリに入れないため、顔は数値と枠だけで作る
struct RecapPeopleTests {
    /// 2026 年 month 月 day 日 12 時 (東京の時刻) に撮った写真。12 時: 日付が変わる境目から離れた時刻で、どの暦でも同じ日に数えるため
    private nonisolated func photo(identifier: String, year: Int = 2026, month: Int, day: Int, isScreenshot: Bool = false) -> LibraryPhoto {
        LibraryPhoto(
            localIdentifier: identifier,
            creationDate: tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!,
            isFavorite: false,
            isScreenshot: isScreenshot
        )
    }

    /// 写真 assetLocalIdentifier に写った、feature の向きの顔。枠は一辺 side の正方形
    private nonisolated func face(_ assetLocalIdentifier: String, feature: [Float], side: Double = 0.2) -> DetectedFace {
        DetectedFace(assetLocalIdentifier: assetLocalIdentifier, feature: feature, boundingBox: CGRect(x: 0.1, y: 0.1, width: side, height: side))
    }

    /// 平面の上で角度 degrees の向きの、長さ 1 の顔の数値 (2 つの顔の類似度は角度の差の cos になる)
    private nonisolated func feature(degrees: Double) -> [Float] {
        [Float(cos(degrees * .pi / 180)), Float(sin(degrees * .pi / 180))]
    }

    /// 写真の少ない月を割り当てきった後は、残りの枚数を写真の多い月に回す。月の中は撮った順に等しい間隔で選ぶ
    @Test func facePhotosAreSpreadAcrossMonths() {
        #expect(
            facePhotoAssetLocalIdentifiers(
                photos: (1...10).map { photo(identifier: "jan-\($0)", month: 1, day: $0) } + (1...2).map { photo(identifier: "feb-\($0)", month: 2, day: $0) },
                year: 2026,
                calendar: tokyoCalendar,
                limit: 6
            ) == ["jan-1", "jan-3", "jan-6", "jan-8", "feb-1", "feb-2"])
    }

    /// スクリーンショットとほかの年の写真は選ばない。上限が写真の枚数より多い時は全部を撮った順に返す
    @Test func facePhotosExcludeScreenshotsAndOtherYears() {
        #expect(
            facePhotoAssetLocalIdentifiers(
                photos: [
                    photo(identifier: "b", month: 3, day: 2),
                    photo(identifier: "screenshot", month: 3, day: 3, isScreenshot: true),
                    photo(identifier: "last-year", year: 2025, month: 3, day: 4),
                    photo(identifier: "a", month: 3, day: 1),
                ],
                year: 2026,
                calendar: tokyoCalendar,
                limit: 100
            ) == ["a", "b"])
    }

    /// 上限が 0 以下の時は 1 枚も選ばない
    @Test(arguments: [0, -1])
    func facePhotosAreEmptyWhenLimitIsNotPositive(limit: Int) {
        #expect(facePhotoAssetLocalIdentifiers(photos: [photo(identifier: "a", month: 1, day: 1)], year: 2026, calendar: tokyoCalendar, limit: limit).isEmpty)
    }

    /// 似た顔を 1 人に束ね、写真の多い人から並べる。1 枚の写真に同じ人の顔が 2 つあっても 1 枚と数え、最少の枚数に満たない人は出さない
    @Test func facesAreGroupedAndSortedByPhotoCount() {
        let people = groupFaces(
            faces: [
                face("p1", feature: feature(degrees: 0)),
                face("p1", feature: feature(degrees: 1)),
                face("p2", feature: feature(degrees: 0)),
                face("p3", feature: feature(degrees: 0)),
                face("p1", feature: feature(degrees: 90)),
                face("p2", feature: feature(degrees: 90)),
                face("p3", feature: feature(degrees: 90)),
                face("p4", feature: feature(degrees: 90)),
                face("p5", feature: feature(degrees: 180)),
                face("p6", feature: feature(degrees: 180)),
            ],
            sameFaceSimilarity: 0.4,
            minimumPhotoCount: 3,
            peopleCount: 8
        )
        #expect(people.map(\.photoCount) == [4, 3])
        #expect(people.map(\.largestFace.feature) == [feature(degrees: 90), feature(degrees: 0)])
    }

    /// 類似度が近さの値以上の顔はつなぎ、近さの値が類似度を超えるとつながない (60 度の差は類似度 0.5。浮動小数点の誤差を避けるため近さの値は 0.0001 下げて渡す)
    @Test(arguments: [(0.5, [2]), (0.51, [1, 1])])
    func sameFaceSimilarityDecidesWhetherFacesJoin(similarity: Double, expectedPhotoCounts: [Int]) {
        #expect(
            groupFaces(
                faces: [face("p1", feature: feature(degrees: 0)), face("p2", feature: feature(degrees: 60))],
                sameFaceSimilarity: similarity - 0.0001,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount).sorted(by: >) == expectedPhotoCounts)
    }

    /// 直接は似ていない顔 (0 度と 100 度) も、間の顔 (50 度) を通してつながれば 1 人にする
    @Test func facesJoinThroughIntermediateFace() {
        #expect(
            groupFaces(
                faces: [face("p1", feature: feature(degrees: 0)), face("p2", feature: feature(degrees: 50)), face("p3", feature: feature(degrees: 100))],
                sameFaceSimilarity: 0.6,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount) == [3])
    }

    /// 枚数が同じ人は、いちばん大きく写った顔の大きい人が先。束の中でいちばん大きい顔を返す。人数は peopleCount まで
    @Test func tiesAreBrokenByLargestFaceAndLimitedToPeopleCount() {
        let faces = [
            face("p1", feature: feature(degrees: 0), side: 0.1),
            face("p2", feature: feature(degrees: 0), side: 0.15),
            face("p1", feature: feature(degrees: 90), side: 0.3),
            face("p2", feature: feature(degrees: 90), side: 0.2),
            face("p1", feature: feature(degrees: 180), side: 0.05),
            face("p2", feature: feature(degrees: 180), side: 0.05),
        ]
        #expect(groupFaces(faces: faces, sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 2).map(\.largestFace) == [faces[2], faces[1]])
        #expect(groupFaces(faces: faces, sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 0).isEmpty)
        #expect(groupFaces(faces: [], sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 8).isEmpty)
    }

    /// 選んだ写真だけで顔を探し、人ごとにいちばん大きく写った顔を切り抜きに渡す
    @Test func loadRecapPeopleDetectsOnlySelectedPhotosAndCropsLargestFace() async {
        let detected = Mutex<[String]>([])
        let cropped = Mutex<[DetectedFace]>([])
        var tuning = RecapTuning.standard
        tuning.facePhotoLimit = 3
        tuning.minimumPersonPhotoCount = 2
        let people = await loadRecapPeople(
            photos: (1...5).map { photo(identifier: "p\($0)", month: 1, day: $0) },
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning,
            detectFaces: { identifier in
                detected.withLock { $0.append(identifier) }
                return [face(identifier, feature: feature(degrees: 0), side: identifier == "p4" ? 0.4 : 0.2)]
            },
            loadFaceImage: { face in
                cropped.withLock { $0.append(face) }
                return nil
            }
        )
        #expect(detected.withLock { $0 } == ["p1", "p2", "p4"])
        #expect(people == [RecapPerson(photoCount: 3, faceImage: nil)])
        #expect(cropped.withLock { $0.map(\.assetLocalIdentifier) } == ["p4"])
    }

    /// 拡大縮小・回転・平行移動で写した点から、その変換をそのまま求める
    @Test func similarityTransformRecoversKnownTransform() throws {
        let known = CGAffineTransform(rotationAngle: .pi / 6).scaledBy(x: 2, y: 2).concatenating(CGAffineTransform(translationX: 5, y: -3))
        let source = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 2), CGPoint(x: 4, y: 9), CGPoint(x: -3, y: 5), CGPoint(x: 7, y: -6)]
        let transform = try #require(similarityTransform(source: source, destination: source.map { $0.applying(known) }))
        for value in zip([transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty], [known.a, known.b, known.c, known.d, known.tx, known.ty]) {
            #expect(abs(value.0 - value.1) < 1e-9)
        }
    }

    /// 点の数が違う・点が 1 つ・点が全部同じ位置の時は変換を求めない
    @Test func similarityTransformIsNilForDegeneratePoints() {
        #expect(similarityTransform(source: [.zero, CGPoint(x: 1, y: 1)], destination: [.zero]) == nil)
        #expect(similarityTransform(source: [.zero], destination: [.zero]) == nil)
        #expect(similarityTransform(source: [CGPoint(x: 3, y: 3), CGPoint(x: 3, y: 3)], destination: [.zero, CGPoint(x: 1, y: 1)]) == nil)
    }

    /// 目鼻の 5 点が揃える先と同じ位置の時は、画素をそのまま写し、赤・緑・青の面の順に並べる
    @Test func sfaceInputCopiesPixelsWhenLandmarksAreAligned() throws {
        let side = sfaceInputSide
        let input = try #require(
            sfaceInput(
                pixels: RGBAPixels(bytes: (0..<side * side).flatMap { index in [UInt8(index % side), UInt8(index / side), 7, 255] }, width: side, height: side),
                landmarks: sfaceAlignedLandmarks
            ))
        #expect(input.count == 3 * side * side)
        for (x, y) in [(0, 0), (37, 51), (111, 111)] {
            #expect(abs(input[y * side + x] - Float(x)) < 1e-3)
            #expect(abs(input[side * side + y * side + x] - Float(y)) < 1e-3)
            #expect(abs(input[2 * side * side + y * side + x] - 7) < 1e-3)
        }
    }

    /// 同梱した顔のモデルを読み込み、1 つの顔から 128 個の数値を返す
    @Test func bundledSFaceModelReturns128Values() async throws {
        #expect(try #require(await SFaceModel().feature(input: [Float](repeating: 128, count: 3 * sfaceInputSide * sfaceInputSide))).count == 128)
    }

    /// モデルの場所が無い時は数値を返さない
    @Test func missingSFaceModelReturnsNil() async {
        #expect(await SFaceModel(modelURL: nil).feature(input: [Float](repeating: 0, count: 3 * sfaceInputSide * sfaceInputSide)) == nil)
    }

    /// 顔の切り抜きは顔の枠の faceCropScale 倍の正方形で、画像からはみ出す時は内側へ動かし、画像の短い辺より大きくしない
    @Test func faceCropRectStaysInsideImage() {
        #expect(faceCropRect(boundingBox: CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2), imageWidth: 1000, imageHeight: 1000) == CGRect(x: 340, y: 340, width: 320, height: 320))
        #expect(faceCropRect(boundingBox: CGRect(x: 0, y: 0.9, width: 0.1, height: 0.1), imageWidth: 1000, imageHeight: 1000) == CGRect(x: 0, y: 840, width: 160, height: 160))
        #expect(faceCropRect(boundingBox: CGRect(x: 0, y: 0, width: 1, height: 1), imageWidth: 800, imageHeight: 600) == CGRect(x: 100, y: 0, width: 600, height: 600))
    }

    /// 丸は行の幅に入るだけ詰め、入らない丸は次の行に送る。1 つで幅を超える丸もその丸だけの行にする
    @Test func peoplePageRowsWrapCircles() {
        #expect(peoplePageRows(diameters: [50, 50, 50], rowWidth: 110, spacing: 10) == [[0, 1], [2]])
        #expect(peoplePageRows(diameters: [200, 50], rowWidth: 110, spacing: 10) == [[0], [1]])
        #expect(peoplePageRows(diameters: [], rowWidth: 110, spacing: 10).isEmpty)
    }

    /// 既定の人数 (8 人) の丸は、iPhone 17 の画面 (402 × 874 ポイント) と共有の画像の比 (1080 × 1920 を 3 で割った大きさ) で、モックの大きさのまま見出しの下に収まる
    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 360, height: 640)])
    func defaultPeopleCountFitsAtMockScale(size: CGSize) {
        let layout = PeoplePage.circleLayout(personCount: RecapTuning.standard.peopleCount, size: size)
        #expect(layout.scale == 1)
        #expect(layout.rows.flatMap { $0 } == Array(0..<RecapTuning.standard.peopleCount))
    }

    /// 人数を増やして収まらない時は、丸を小さくして収める (倍率が下限の 0.3 以上で返るのは収まった時だけ)
    @Test func manyPeopleShrinkToFit() {
        let layout = PeoplePage.circleLayout(personCount: 30, size: CGSize(width: 402, height: 874))
        #expect(layout.scale < 1)
        #expect(layout.scale >= 0.3)
        #expect(layout.rows.flatMap { $0 } == Array(0..<30))
    }

    /// 見本の顔の絵は、丸に切り抜いて見せる正方形の画像で、人ごとに地の色が違う
    @Test func sampleFaceImagesAreSquareAndDifferPerPerson() throws {
        let images = try sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: .mock).map { try #require(sampleRecapFaceImage(face: $0)) }
        #expect(images.map(\.width) == [256, 256])
        #expect(images.map(\.height) == [256, 256])
        #expect(images[0].dataProvider?.data as Data? != images[1].dataProvider?.data as Data?)
    }

    /// 見本の顔は、写真の通し番号 (月 × 1000 + 月の中の番号) を割り切る間隔の人だけが写る。見本の形でない識別子と人のいない組では誰も写らない
    @Test func sampleFacesFollowPhotoIntervals() {
        // 1000 は 2 と 4 で割り切れ、3・6・9・15 では割り切れない
        #expect(sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: .mock).map { $0.feature.firstIndex(of: 1) } == [0, 2])
        #expect(sampleRecapFaces(assetLocalIdentifier: "photo-1-0", peopleSet: .mock).isEmpty)
        #expect(sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: .noPeople).isEmpty)
    }
}
