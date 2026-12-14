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

    /// 写真 assetLocalIdentifier に写った、feature の向きの顔。枠は一辺 side の正方形で、顔を調べる正方形の画像 (一辺 facePhotoLongEdgePixels) の上の大きさ
    private nonisolated func face(assetLocalIdentifier: String, feature: [Float], side: Double = 0.2) -> DetectedFace {
        DetectedFace(
            assetLocalIdentifier: assetLocalIdentifier, feature: feature, boundingBox: CGRect(x: 0.1, y: 0.1, width: side, height: side),
            sidePixels: side * Double(facePhotoLongEdgePixels))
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
                face(assetLocalIdentifier: "p1", feature: feature(degrees: 0)),
                face(assetLocalIdentifier: "p1", feature: feature(degrees: 1)),
                face(assetLocalIdentifier: "p2", feature: feature(degrees: 0)),
                face(assetLocalIdentifier: "p3", feature: feature(degrees: 0)),
                face(assetLocalIdentifier: "p1", feature: feature(degrees: 90)),
                face(assetLocalIdentifier: "p2", feature: feature(degrees: 90)),
                face(assetLocalIdentifier: "p3", feature: feature(degrees: 90)),
                face(assetLocalIdentifier: "p4", feature: feature(degrees: 90)),
                face(assetLocalIdentifier: "p5", feature: feature(degrees: 180)),
                face(assetLocalIdentifier: "p6", feature: feature(degrees: 180)),
            ],
            minimumFaceSidePixels: 0,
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
                faces: [face(assetLocalIdentifier: "p1", feature: feature(degrees: 0)), face(assetLocalIdentifier: "p2", feature: feature(degrees: 60))],
                minimumFaceSidePixels: 0,
                sameFaceSimilarity: similarity - 0.0001,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount).sorted(by: >) == expectedPhotoCounts)
    }

    /// 顔の枠の長い辺が下限ちょうどの顔は束ね、下限より小さい顔は束ねない (同じ向きの顔でも、小さい顔の写真は枚数に数えない)
    @Test(arguments: [(64.0, [3]), (64.001, [2])])
    func smallFacesAreNotGrouped(minimumFaceSidePixels: Double, expectedPhotoCounts: [Int]) {
        #expect(
            groupFaces(
                faces: [
                    face(assetLocalIdentifier: "p1", feature: feature(degrees: 0)),
                    face(assetLocalIdentifier: "p2", feature: feature(degrees: 0)),
                    // 64 / facePhotoLongEdgePixels: 顔を調べる画像の上で一辺 64 ピクセルの顔
                    face(assetLocalIdentifier: "p3", feature: feature(degrees: 0), side: 64 / Double(facePhotoLongEdgePixels)),
                ],
                minimumFaceSidePixels: minimumFaceSidePixels,
                sameFaceSimilarity: 0.4,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount) == expectedPhotoCounts)
    }

    /// 類似度を 512 行ずつ求める時も、前の 512 行の顔と後ろの顔、後ろの 512 行の中の顔どうしを、ほかの顔と混ぜずにつなぐ。
    /// 600 個のうち 6 個だけが 3 人の顔で、ほかは数値が 0 の顔 (どの顔とも類似度 0)。100 番と 560 番は前と後ろにまたがり、520 番と 590 番・530 番と 580 番は後ろの中にある
    @Test func facesAreGroupedAcrossSimilarityBlocks() {
        #expect(
            groupFaces(
                faces: (0..<600).map { index in
                    face(
                        assetLocalIdentifier: "p\(index)",
                        feature: [100: feature(degrees: 0), 560: feature(degrees: 0), 520: feature(degrees: 90), 590: feature(degrees: 90), 530: feature(degrees: 180), 580: feature(degrees: 180)][index] ?? [0, 0])
                },
                minimumFaceSidePixels: 0,
                sameFaceSimilarity: 0.52,
                minimumPhotoCount: 2,
                peopleCount: 8
            ).map { $0.photoCount } == [2, 2, 2])
    }

    /// 直接は似ていない顔 (0 度と 100 度) も、間の顔 (50 度) を通してつながれば 1 人にする
    @Test func facesJoinThroughIntermediateFace() {
        #expect(
            groupFaces(
                faces: [face(assetLocalIdentifier: "p1", feature: feature(degrees: 0)), face(assetLocalIdentifier: "p2", feature: feature(degrees: 50)), face(assetLocalIdentifier: "p3", feature: feature(degrees: 100))],
                minimumFaceSidePixels: 0,
                sameFaceSimilarity: 0.6,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount) == [3])
    }

    /// 枚数が同じ人は、いちばん大きく写った顔の大きい人が先。束の中でいちばん大きい顔を返す。人数は peopleCount まで
    @Test func tiesAreBrokenByLargestFaceAndLimitedToPeopleCount() {
        let faces = [
            face(assetLocalIdentifier: "p1", feature: feature(degrees: 0), side: 0.1),
            face(assetLocalIdentifier: "p2", feature: feature(degrees: 0), side: 0.15),
            face(assetLocalIdentifier: "p1", feature: feature(degrees: 90), side: 0.3),
            face(assetLocalIdentifier: "p2", feature: feature(degrees: 90), side: 0.2),
            face(assetLocalIdentifier: "p1", feature: feature(degrees: 180), side: 0.05),
            face(assetLocalIdentifier: "p2", feature: feature(degrees: 180), side: 0.05),
        ]
        #expect(groupFaces(faces: faces, minimumFaceSidePixels: 0, sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 2).map(\.largestFace) == [faces[2], faces[1]])
        #expect(groupFaces(faces: faces, minimumFaceSidePixels: 0, sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 0).isEmpty)
        #expect(groupFaces(faces: [], minimumFaceSidePixels: 0, sameFaceSimilarity: 0.4, minimumPhotoCount: 1, peopleCount: 8).isEmpty)
    }

    /// 長さの違う数値も向きで比べる (長さ 1 に揃えてから比べる)。長さ 0 の数値と、数の違う数値は、どの顔ともつながない
    @Test(arguments: [
        ([Float(3), 0], [Float(0.5), 0], [2]),
        ([Float(1), 0], [Float(0), 0], [1, 1]),
        ([Float(1), 0], [Float(1), 0, 0], [1, 1]),
    ])
    func facesAreComparedByDirection(first: [Float], second: [Float], expectedPhotoCounts: [Int]) {
        #expect(
            groupFaces(
                faces: [face(assetLocalIdentifier: "p1", feature: first), face(assetLocalIdentifier: "p2", feature: second)],
                minimumFaceSidePixels: 0,
                sameFaceSimilarity: 0.4,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.photoCount) == expectedPhotoCounts)
    }

    /// 枚数も顔の大きさも同じ人は、いちばん大きく写った顔の写真の識別子の順に並べる
    @Test func tiesAreBrokenByAssetLocalIdentifier() {
        #expect(
            groupFaces(
                faces: [face(assetLocalIdentifier: "b", feature: feature(degrees: 0)), face(assetLocalIdentifier: "a", feature: feature(degrees: 180))],
                minimumFaceSidePixels: 0,
                sameFaceSimilarity: 0.4,
                minimumPhotoCount: 1,
                peopleCount: 8
            ).map(\.largestFace.assetLocalIdentifier) == ["a", "b"])
    }

    /// 途中で取り消された時は、まだ調べ始めていない写真を調べず、そこまでに見つけた顔で束ねる。
    /// 同時に調べる数を 1 にして、1 枚目を調べている間に loadRecapPeople を呼んだ処理が取り消された時に、2 枚目以降を始めないことを見る
    /// (同時に調べる数が 2 以上なら、取り消す前に始めた写真は調べ終える)
    @Test func loadRecapPeopleStopsWhenCancelled() async {
        let detected = Mutex<[String]>([])
        let caller = Mutex<Task<[RecapPerson], Never>?>(nil)
        var tuning = RecapTuning.standard
        tuning.minimumPersonPhotoCount = 1
        tuning.concurrentScanCount = 1
        let (callerStored, callerStoredContinuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            // 呼んだ処理 (この Task) を detectFaces から取り消せるよう、caller に入れ終えるまで待ってから呼ぶ
            for await _ in callerStored { break }
            return await loadRecapPeople(
                photos: (1...3).map { photo(identifier: "p\($0)", month: 1, day: $0) },
                year: 2026,
                calendar: tokyoCalendar,
                tuning: tuning,
                detectFaces: { identifier in
                    detected.withLock { $0.append(identifier) }
                    caller.withLock { $0?.cancel() }
                    return [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))]
                },
                loadFaceImage: { _ in nil }
            )
        }
        caller.withLock { $0 = task }
        callerStoredContinuation.yield()
        #expect(await task.value == [RecapPerson(photoCount: 1, faceImage: nil)])
        #expect(detected.withLock { $0 } == ["p1"])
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
                return [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0), side: identifier == "p4" ? 0.4 : 0.2)]
            },
            loadFaceImage: { face in
                cropped.withLock { $0.append(face) }
                return nil
            }
        )
        // 同時に調べるため、detectFaces を呼ぶ順は決まらない
        #expect(detected.withLock { $0 }.sorted() == ["p1", "p2", "p4"])
        #expect(people == [RecapPerson(photoCount: 3, faceImage: nil)])
        #expect(cropped.withLock { $0.map(\.assetLocalIdentifier) } == ["p4"])
    }

    /// detectFaces が投げた写真は、顔を足さずに調べ終えたと数え、その枚数を進み具合の failedPhotoCount に入れる。投げなかった写真の顔だけで束ねる
    @Test func loadRecapPeopleCountsFailedPhotos() async {
        let progresses = Mutex<[RecapPeopleProgress]>([])
        var tuning = RecapTuning.standard
        tuning.minimumPersonPhotoCount = 1
        #expect(
            await loadRecapPeople(
                photos: (1...4).map { photo(identifier: "p\($0)", month: 1, day: $0) },
                year: 2026,
                calendar: tokyoCalendar,
                tuning: tuning,
                detectFaces: { identifier in
                    guard identifier == "p1" || identifier == "p3" else { throw CocoaError(.fileReadUnknown) }
                    return [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))]
                },
                loadFaceImage: { _ in nil },
                onProgress: { progress in progresses.withLock { $0.append(progress) } }
            ) == [RecapPerson(photoCount: 2, faceImage: nil)])
        #expect(progresses.withLock { $0.last.map { [$0.scannedPhotoCount, $0.failedPhotoCount] } } == [4, 2])
        // 調べ損ねた枚数は調べ終えた枚数を超えず、減らない
        #expect(progresses.withLock { $0.allSatisfy { $0.failedPhotoCount <= $0.scannedPhotoCount } })
        #expect(progresses.withLock { zip($0, $0.dropFirst()).allSatisfy { $0.failedPhotoCount <= $1.failedPhotoCount } })
    }

    /// どの写真も投げなかった時は failedPhotoCount が 0 のまま (投げた写真だけを数える)
    @Test func loadRecapPeopleCountsNoFailedPhotosWhenAllSucceed() async {
        let progresses = Mutex<[RecapPeopleProgress]>([])
        _ = await loadRecapPeople(
            photos: (1...4).map { photo(identifier: "p\($0)", month: 1, day: $0) },
            year: 2026,
            calendar: tokyoCalendar,
            tuning: .standard,
            detectFaces: { _ in [] },
            loadFaceImage: { _ in nil },
            onProgress: { progress in progresses.withLock { $0.append(progress) } }
        )
        #expect(progresses.withLock { $0.map(\.failedPhotoCount) } == [0, 0, 0, 0])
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

    /// 横の位置が x の画素の赤が x になる、112 × 112 の画像
    private nonisolated func horizontalGradientPixels() -> RGBAPixels {
        RGBAPixels(bytes: (0..<sfaceInputSide * sfaceInputSide).flatMap { index in [UInt8(index % sfaceInputSide), 0, 0, 255] }, width: sfaceInputSide, height: sfaceInputSide)
    }

    /// 5 点をずらす量 (dx, dy) と、高さ 50 の行の横の位置 x で期待する赤の値
    nonisolated private static let shiftedLandmarkCases: [(dx: Double, dy: Double, expectedRedValues: [(x: Int, red: Float)])] = [
        (10, 0, [(0, 10), (101, 111), (105, 0)]),
        (0.5, 0, [(20, 20.5), (60, 60.5)]),
        (-10, 0, [(5, 0), (50, 40)]),
        (0, 70, [(30, 0)]),
        (0, -60, [(30, 0)]),
        (0, 30, [(30, 30)]),
    ]

    /// 目鼻の 5 点が揃える先から (dx, dy) ずれている時は、ずれた分だけ先の画素を写す (高さ 50 の行の赤を見る)。
    /// 半端なずれは隣の 2 つの画素を混ぜ、元の画像の外 (右・左・下・上) に当たる画素は 0 にする
    @Test(arguments: shiftedLandmarkCases)
    func sfaceInputFollowsShiftedLandmarks(dx: Double, dy: Double, expectedRedValues: [(x: Int, red: Float)]) throws {
        let input = try #require(sfaceInput(pixels: horizontalGradientPixels(), landmarks: sfaceAlignedLandmarks.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }))
        for expected in expectedRedValues {
            #expect(abs(input[50 * sfaceInputSide + expected.x] - expected.red) < 0.05)
        }
    }

    /// Vision の点 (左下が原点) は上下を反転して左上を原点にし、瞳は x の小さい方を先に、口は唇の左端と右端を使い、鼻は点の重心にする
    @Test func visionFaceFlipsAndOrdersLandmarks() throws {
        let face = try #require(
            visionFace(
                boundingBox: CGRect(x: 0.2, y: 0.1, width: 0.4, height: 0.3),
                leftPupil: [CGPoint(x: 70, y: 80)],
                rightPupil: [CGPoint(x: 30, y: 82)],
                nose: [CGPoint(x: 48, y: 60), CGPoint(x: 52, y: 64)],
                outerLips: [CGPoint(x: 40, y: 40), CGPoint(x: 35, y: 42), CGPoint(x: 65, y: 41), CGPoint(x: 50, y: 36)],
                imageHeight: 100
            ))
        #expect(face.landmarks == [CGPoint(x: 30, y: 18), CGPoint(x: 70, y: 20), CGPoint(x: 50, y: 38), CGPoint(x: 35, y: 58), CGPoint(x: 65, y: 59)])
        #expect(abs(face.boundingBox.minY - 0.6) < 1e-9)
        #expect((face.boundingBox.minX, face.boundingBox.width, face.boundingBox.height) == (0.2, 0.4, 0.3))
    }

    /// 唇の点が 1 つも無い時は、口の端を決められないため顔を返さない
    @Test func visionFaceIsNilWithoutLips() {
        #expect(
            visionFace(boundingBox: .zero, leftPupil: [.zero], rightPupil: [.zero], nose: [.zero], outerLips: [], imageHeight: 100) == nil)
    }

    /// 壊れた目鼻の点 (桁の外れた値・数でない値) の時は、落ちずに nil を返す (simulator の計測で、Vision の返した点からアプリが落ちた。issue #110)。
    /// 桁が大きくても Int32 に収まる時は、画像の外として 0 で埋めた入力を返す
    @Test(arguments: [
        (scale: 1e30, isNil: true),
        (scale: .infinity, isNil: true),
        (scale: .nan, isNil: true),
        (scale: 1e5, isNil: false),
    ])
    func sfaceInputIsNilWithBrokenLandmarks(scale: Double, isNil: Bool) {
        #expect((sfaceInput(pixels: horizontalGradientPixels(), landmarks: sfaceAlignedLandmarks.map { CGPoint(x: $0.x * scale, y: $0.y * scale) }) == nil) == isNil)
    }

    /// 目鼻の点が 5 つ揃っていない時は、向きを揃えられないため入力を作らない
    @Test func sfaceInputIsNilWithoutFiveLandmarks() {
        #expect(sfaceInput(pixels: horizontalGradientPixels(), landmarks: Array(sfaceAlignedLandmarks.prefix(4))) == nil)
    }

    /// 一辺 side ピクセルの、灰色一色の画像 (顔が写っていない)
    private nonisolated func blankImage(side: Int) throws -> CGImage {
        let context = try #require(
            CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return try #require(context.makeImage())
    }

    /// 顔の写っていない画像 (一色の画像) からは顔を見つけない
    @Test func noFacesInBlankImage() async throws {
        let image = try blankImage(side: 200)
        #expect(try await detectVisionFaces(image: image).isEmpty)
        #expect(try await detectFaces(image: image, assetLocalIdentifier: "blank", model: SFaceModel()).isEmpty)
    }

    /// CPU のコアの数より多い写真を同時に調べても、止まらずに全部を調べ終える
    /// (Vision が Swift Concurrency のスレッドを全部塞ぐと、1 枚も進まなくなる。simulator の計測で起きた。issue #110)
    @Test(.timeLimit(.minutes(1))) func visionFinishesWithMoreConcurrentCallsThanCores() async throws {
        let image = try blankImage(side: 200)
        try await withThrowingTaskGroup(of: Bool.self) { group in
            // 4: コアの数より多い呼び出しが同時に待つ状態を、コアの数が少ない runner でも確実に作る倍率 (コアの数ちょうどでは、空いたコアにすぐ入り待ちが生まれないことがある)
            for _ in 0..<ProcessInfo.processInfo.activeProcessorCount * 4 {
                group.addTask { try await !detectVisionFaces(image: image).isEmpty }
            }
            for try await hasFace in group {
                #expect(!hasFace)
            }
        }
    }

    /// 顔の大きさは、画像の上での顔の枠の長い辺のピクセル数 (縦長の画像で枠の縦が長い時は縦、横長の画像で枠の横が長い時は横)
    @Test func faceSidePixelsIsLongerSideOfBoundingBox() {
        #expect(faceSidePixels(boundingBox: CGRect(x: 0, y: 0, width: 0.1, height: 0.1), imageWidth: 768, imageHeight: 1024) == 102.4)
        #expect(faceSidePixels(boundingBox: CGRect(x: 0, y: 0, width: 0.2, height: 0.1), imageWidth: 1024, imageHeight: 768) == 204.8)
        #expect(faceSidePixels(boundingBox: CGRect(x: 0, y: 0, width: 0.1, height: 0.05), imageWidth: 400, imageHeight: 1024) == 51.2)
    }

    /// 見本の顔は、どの組でも小さい顔として外す大きさ (RecapTuning.standard.minimumFaceSidePixels) より大きい (人のページの見本が出なくならないため)
    @Test func sampleFacesAreLargerThanMinimumFaceSide() {
        for peopleSet in SampleRecapPeopleSet.allCases {
            for face in sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: peopleSet) {
                #expect(face.sidePixels > RecapTuning.standard.minimumFaceSidePixels)
            }
        }
    }

    /// 写真 "a" (2026 年 1 月 1 日に撮った写真) に合わせて整えた、ファイルに保存しない顔の置き場 (整えた後は調べた結果を覚える)
    private func preparedPhotoFacesStore() async -> PhotoFacesStore {
        let store = PhotoFacesStore(fileURL: nil)
        await store.prepare(photos: [photo(identifier: "a", month: 1, day: 1)], version: currentPhotoFacesVersion)
        return store
    }

    /// 顔のモデルを使えない時は、顔が無かった時の空を返さずに投げる (調べ損ねた結果を覚えないため)
    @Test func detectFacesThrowsWhenModelIsUnavailable() async throws {
        await #expect(throws: FaceDetectionError.unavailableFeature) {
            try await detectFaces(image: try blankImage(side: 200), assetLocalIdentifier: "blank", model: SFaceModel(modelURL: nil))
        }
    }

    /// 目鼻の点が壊れた顔がある時は、その顔を飛ばさずに投げる (顔のある写真を、顔の無い写真として保存しないため)。壊れていない顔だけの時は、その顔を返す
    @Test func detectedFacesThrowsWithBrokenLandmarks() async throws {
        let image = try blankImage(side: sfaceInputSide)
        let pixels = try #require(rgbaPixels(image: image))
        /// 目鼻の点が landmarks の、画像いっぱいの顔
        func visionFace(landmarks: [CGPoint]) -> VisionFace {
            VisionFace(boundingBox: CGRect(x: 0, y: 0, width: 1, height: 1), landmarks: landmarks)
        }
        #expect(
            try await detectedFaces(
                visionFaces: [visionFace(landmarks: sfaceAlignedLandmarks)], image: image, pixels: pixels, assetLocalIdentifier: "a", model: SFaceModel()
            ).count == 1)
        await #expect(throws: FaceDetectionError.brokenLandmarks) {
            try await detectedFaces(
                visionFaces: [visionFace(landmarks: sfaceAlignedLandmarks), visionFace(landmarks: sfaceAlignedLandmarks.map { _ in CGPoint(x: Double.nan, y: .nan) })],
                image: image, pixels: pixels, assetLocalIdentifier: "a", model: SFaceModel()
            )
        }
    }

    /// 写真を読めなかった時は投げ、その結果を覚えずに次は読み直す (一時的に読めなかった写真の人を、アプリを動かしている間ずっと落とさないため)
    @Test func libraryPhotoFacesRetriesWhenImageIsUnreadable() async throws {
        let store = await preparedPhotoFacesStore()
        let recorder = CallRecorder()
        for _ in 0..<2 {
            await #expect(throws: CocoaError.self) {
                try await libraryPhotoFaces(
                    assetLocalIdentifier: "a", model: SFaceModel(), store: store,
                    loadImage: { assetLocalIdentifier, _ in
                        recorder.record(assetLocalIdentifier: assetLocalIdentifier)
                        throw CocoaError(.fileReadUnknown)
                    }
                )
            }
        }
        #expect(recorder.recorded == ["a", "a"])
    }

    /// 顔のモデルを使えない時は投げ、その結果を覚えずに次は調べ直す
    @Test func libraryPhotoFacesRetriesWhenModelIsUnavailable() async throws {
        let store = await preparedPhotoFacesStore()
        let recorder = CallRecorder()
        for _ in 0..<2 {
            await #expect(throws: FaceDetectionError.unavailableFeature) {
                try await libraryPhotoFaces(
                    assetLocalIdentifier: "a", model: SFaceModel(modelURL: nil), store: store,
                    loadImage: { assetLocalIdentifier, _ in
                        recorder.record(assetLocalIdentifier: assetLocalIdentifier)
                        return try blankImage(side: 200)
                    }
                )
            }
        }
        #expect(recorder.recorded == ["a", "a"])
    }

    /// 顔を調べ終えた写真は、顔が無かった結果も覚えて 2 回目は読まない
    @Test func libraryPhotoFacesRemembersDetectedResult() async throws {
        let store = await preparedPhotoFacesStore()
        let recorder = CallRecorder()
        for _ in 0..<2 {
            #expect(
                try await libraryPhotoFaces(
                    assetLocalIdentifier: "a", model: SFaceModel(), store: store,
                    loadImage: { assetLocalIdentifier, _ in
                        recorder.record(assetLocalIdentifier: assetLocalIdentifier)
                        return try blankImage(side: 200)
                    }
                ).isEmpty)
        }
        #expect(recorder.recorded == ["a"])
    }

    /// 番号を 2 進数で上下の桁を逆にした順に並べ、元の要素を 1 つずつ持つ。10 個は 0, 8, 4, 2, 6, 1, 9, 5, 3, 7 の順 (4 桁で 10 以上になる番号は飛ばす)
    @Test func evenlySpreadOrderReversesBits() {
        #expect(evenlySpreadOrder(items: Array(0..<10)) == [0, 8, 4, 2, 6, 1, 9, 5, 3, 7])
    }

    /// どの数でも元の要素を 1 つずつ持つ (空・1 個・2 の累乗でない数・2 の累乗 + 1 を含む)
    @Test(arguments: [0, 1, 2, 3, 17, 1000, 20_000])
    func evenlySpreadOrderKeepsItems(count: Int) {
        #expect(evenlySpreadOrder(items: Array(0..<count)).sorted() == Array(0..<count))
    }

    /// 8 の倍数の数では、先頭の 1/8 を取ると、全体を 8 つに分けたどの区間からも拾っている (調べ始めてすぐの途中の結果が 1 年の一部に偏らない)
    @Test(arguments: [64, 1000, 20_000])
    func evenlySpreadOrderSpreadsPrefix(count: Int) {
        #expect(Set(evenlySpreadOrder(items: Array(0..<count)).prefix(count / 8).map { $0 * 8 / count }) == Set(0..<8))
    }

    /// 全部を調べ終える前にも、調べた枚数が 16 になった時から途中の結果を渡し、最後に全部の顔で束ねた結果を渡して返す。
    /// 調べる順は 1 年に均等に散らばる順 (撮った順の 0 番目の次は真ん中の 32 番目) で、進み具合は 1 枚ごとに渡す
    @Test func loadRecapPeoplePassesPartialPeopleWhileScanning() async {
        let detected = Mutex<[String]>([])
        let updates = Mutex<[[Int]]>([])
        let progresses = Mutex<[RecapPeopleProgress]>([])
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = 1
        let photos = (1...31).map { photo(identifier: String(format: "p%02d", $0 - 1), month: 1, day: $0) } + (1...9).map { photo(identifier: String(format: "p%02d", $0 + 30), month: 2, day: $0) }
        let people = await loadRecapPeople(
            photos: photos,
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning,
            detectFaces: { identifier in
                detected.withLock { $0.append(identifier) }
                return [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))]
            },
            loadFaceImage: { _ in nil },
            onProgress: { progress in progresses.withLock { $0.append(progress) } },
            onPeople: { people in updates.withLock { $0.append(people.map(\.photoCount)) } }
        )
        #expect(people == [RecapPerson(photoCount: 40, faceImage: nil)])
        #expect(Array(detected.withLock { $0 }.prefix(3)) == ["p00", "p32", "p16"])
        let photoCounts = updates.withLock { $0 }
        // 16 枚・32 枚で途中の結果を渡す。テストを動かす端末が遅く 1 秒ごとの束ね直しが挟まった時は、最少の枚数 (3 枚) に満たない間の空の結果と、
        // 16 枚・32 枚以外の枚数の結果が増えるが、人は 1 人のままで枚数は減らない
        #expect(photoCounts.contains([16]))
        #expect(photoCounts.contains([32]))
        #expect(photoCounts.last == [40])
        #expect(photoCounts.filter { !$0.isEmpty }.allSatisfy { $0.count == 1 })
        #expect(photoCounts.flatMap { $0 } == photoCounts.flatMap { $0 }.sorted())
        #expect(progresses.withLock { $0.map(\.scannedPhotoCount) } == Array(1...40))
        #expect(progresses.withLock { $0.allSatisfy { $0.totalPhotoCount == 40 } })
    }

    /// 調べた枚数が倍にならなくても、前の束ね直しから recapPeopleRegroupMinimumIntervalSeconds 秒たてば、そこまでに見つけた顔で束ねた人を渡す。
    /// 10 枚は最初に束ね直す 16 枚に届かないため、最後より前の結果は時間で束ね直したものだけになる。5 枚目を調べるのに 1 秒より長くかかる
    @Test func loadRecapPeoplePassesPartialPeopleAfterRegroupInterval() async {
        let detectedCount = Mutex(0)
        let updates = Mutex<[[Int]]>([])
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = 1
        let people = await loadRecapPeople(
            photos: (1...10).map { photo(identifier: "p\($0)", month: 1, day: $0) },
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning,
            detectFaces: { identifier in
                if detectedCount.withLock({ count in
                    count += 1
                    return count
                }) == 5 {
                    try? await Task.sleep(for: .seconds(recapPeopleRegroupMinimumIntervalSeconds + 0.1))
                }
                return [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))]
            },
            loadFaceImage: { _ in nil },
            onPeople: { people in updates.withLock { $0.append(people.map(\.photoCount)) } }
        )
        #expect(people == [RecapPerson(photoCount: 10, faceImage: nil)])
        // テストを動かす端末が遅く、5 枚目より前にも 1 秒たった時は、その枚数の結果も増える
        #expect(updates.withLock { $0 }.dropLast().contains([5]))
        #expect(updates.withLock { $0 }.last == [10])
    }

    /// 調べる順によらず、顔を撮った順に並べて束ねる (いちばん大きい顔が同じ大きさで並んだ時に、撮った順で先の写真の顔を切り抜く)。
    /// 撮った順で 1 番目の写真 p0 には顔が無く、調べる順は p0 → p2 → p1 → p3 になる
    @Test func loadRecapPeopleGroupsFacesInTakenOrder() async {
        let cropped = Mutex<[String]>([])
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = 1
        #expect(
            await loadRecapPeople(
                photos: (0...3).map { photo(identifier: "p\($0)", month: 1, day: $0 + 1) },
                year: 2026,
                calendar: tokyoCalendar,
                tuning: tuning,
                detectFaces: { identifier in identifier == "p0" ? [] : [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))] },
                loadFaceImage: { face in
                    cropped.withLock { $0.append(face.assetLocalIdentifier) }
                    return nil
                }
            ) == [RecapPerson(photoCount: 3, faceImage: nil)])
        #expect(cropped.withLock { $0 } == ["p1"])
    }

    /// 途中で束ねた時に切り抜きを読めなかった顔は、最後に束ねる時に読み直し、読めた切り抜きを最後の結果に付ける。読めた切り抜きは読み直さない。
    /// 20 枚は 16 枚で途中の結果を束ねるため、切り抜きを読むのは 16 枚の時 (読めない) と最後 (読める) の 2 回になる
    @Test func loadRecapPeopleRetriesFaceImageThatFailedToLoad() async {
        let loadCount = Mutex(0)
        let updates = Mutex<[Bool]>([])
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = 1
        let people = await loadRecapPeople(
            photos: (1...20).map { photo(identifier: "p\($0)", month: 1, day: $0) },
            year: 2026,
            calendar: tokyoCalendar,
            tuning: tuning,
            detectFaces: { identifier in [face(assetLocalIdentifier: identifier, feature: feature(degrees: 0))] },
            loadFaceImage: { face in
                loadCount.withLock { count in
                    count += 1
                    return count
                } == 1 ? nil : sampleRecapFaceImage(face: face)
            },
            onPeople: { people in updates.withLock { $0.append(people.first?.faceImage != nil) } }
        )
        #expect(people.map(\.photoCount) == [20])
        #expect(people.first?.faceImage != nil)
        #expect(updates.withLock { $0 }.first == false)
        #expect(updates.withLock { $0 }.last == true)
        // テストを動かす端末が遅く 1 秒ごとの束ね直しが挟まった時は、読めた後の束ね直しで読み直さないことも見る
        #expect(loadCount.withLock { $0 } == 2)
    }

    /// 顔の切り抜きは、faceCropRect の正方形の大きさの画像になる
    @Test func croppedFaceImageHasCropRectSize() throws {
        let image = try #require(croppedFaceImage(image: try blankImage(side: 1000), face: face(assetLocalIdentifier: "p1", feature: feature(degrees: 0))))
        #expect((image.width, image.height) == (320, 320))
    }

    /// 同梱した顔のモデルを読み込み、1 つの顔から 128 個の数値を返す。入力が違えば違う数値を返す
    @Test func bundledSFaceModelReturns128Values() async throws {
        let uniform = try #require(await SFaceModel().feature(input: [Float](repeating: 128, count: 3 * sfaceInputSide * sfaceInputSide)))
        #expect(uniform.count == 128)
        // 入力を写さずに同じ値を返していないことを、別の入力 (横に明るさの変わる画像) で数値が変わることで確かめる
        #expect(try #require(await SFaceModel().feature(input: (0..<3 * sfaceInputSide * sfaceInputSide).map { Float($0 % sfaceInputSide) * 2 })) != uniform)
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

    /// 小さくしても収まらない人数でも、倍率は下限 (0.3) を少し下回ったところで止め、全員を並べる
    @Test func circleScaleStopsAtLowerBound() {
        let layout = PeoplePage.circleLayout(personCount: 500, size: CGSize(width: 402, height: 874))
        #expect(layout.scale < 0.3)
        #expect(layout.scale >= 0.3 * 0.9)
        #expect(layout.rows.flatMap { $0 } == Array(0..<500))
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
        // 100000 は 2 と 4 で割り切れ、3・6・9・15 では割り切れない
        #expect(sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: .mock).map { $0.feature.firstIndex(of: 1) } == [0, 2])
        for identifier in ["photo-1-0", "sample-1", "sample-a-0", "sample-1-b"] {
            #expect(sampleRecapFaces(assetLocalIdentifier: identifier, peopleSet: .mock).isEmpty)
        }
        #expect(sampleRecapFaces(assetLocalIdentifier: "sample-1-0", peopleSet: .noPeople).isEmpty)
    }
}
