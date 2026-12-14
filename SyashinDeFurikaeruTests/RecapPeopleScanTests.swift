import CoreGraphics
import Foundation
import Synchronization
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// 最初の画面が振り返りを開く前から一緒に写った人を調べ、途中の結果を人のページに渡す処理 (RecapPeopleScan) のテスト。
/// 写真の読み出しと顔の検出は見本の関数に差し替え、顔は数値と枠だけで作る (実在の人の写真をリポジトリに入れないため)
@MainActor
struct RecapPeopleScanTests {
    /// 2026 年 1 月 day 日 12 時に撮った写真。RecapPeopleScan が年を数える暦 (recapCalendar。端末の時間帯) で作る。
    /// ほかの時間帯の時刻で作ると、テストを動かす端末の時間帯によって 1 月 1 日の写真が前の年に入り、調べる写真の数が変わるため
    private func photo(identifier: String, day: Int) -> LibraryPhoto {
        LibraryPhoto(
            localIdentifier: identifier,
            creationDate: recapCalendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: 12))!,
            isFavorite: false,
            isScreenshot: false
        )
    }

    /// 1 月 1 日から count 日間、1 日 1 枚ずつ撮った写真 (識別子は p0, p1, …)
    private func photos(count: Int) -> [LibraryPhoto] {
        (0..<count).map { photo(identifier: "p\($0)", day: $0 + 1) }
    }

    /// 写真 assetLocalIdentifier に写った、いつも同じ人の顔 (枠は一辺 0.2 の正方形で、束ねる顔の大きさの下限より大きい)
    private nonisolated func samePersonFace(assetLocalIdentifier: String) -> DetectedFace {
        DetectedFace(
            assetLocalIdentifier: assetLocalIdentifier, feature: [1, 0], boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2),
            sidePixels: 0.2 * Double(facePhotoLongEdgePixels))
    }

    /// 同時に調べる数を 1 にした調整する値 (調べる順と途中の結果を決まったものにするため)
    private var sequentialTuning: RecapTuning {
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = 1
        return tuning
    }

    /// condition が true になるまで、10 ミリ秒ごとに見直して待つ。5 秒: 見本の顔を数十枚調べるのに十分に長く、壊れた時にテストが止まり続けない長さ。
    /// 5 秒たっても true にならなければ false を返す
    private func waitUntil(condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    /// 調べ終える前に、そこまでに見つけた人を people に入れる (人のページは調べている間も人を並べ直す)。調べ終えると全部の写真で束ねた人に変わる。
    /// 20 枚を調べた所で顔の検出を止めて、途中の状態を見る
    @Test func partialPeopleAreShownBeforeFinishing() async {
        let released = Mutex(false)
        let detectedCount = Mutex(0)
        let recorder = RecapTimingRecorder()
        let scan = RecapPeopleScan()
        scan.start(
            photos: photos(count: 40), year: 2026, tuning: sequentialTuning,
            detectFaces: { identifier in
                while detectedCount.withLock({ $0 }) >= 20, !released.withLock({ $0 }), !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                detectedCount.withLock { $0 += 1 }
                return [samePersonFace(assetLocalIdentifier: identifier)]
            },
            photoFacesStore: PhotoFacesStore(fileURL: nil),
            loadFaceImage: { _ in nil },
            timingRecorder: recorder
        )
        #expect(await waitUntil { scan.progress?.scannedPhotoCount == 20 })
        #expect(!scan.isFinished)
        // 16 枚で束ね直した後、1 秒ごとの束ね直しが 20 枚までの間に挟まることがある (21 枚目を待たせている間は 20 枚まで)
        #expect((16...20).contains(scan.people?.first?.photoCount ?? 0))
        #expect(scan.people?.count == 1)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.people == [RecapPerson(photoCount: 40, faceImage: nil)])
        #expect(scan.progress?.scannedPhotoCount == 40)
        #expect(scan.progress?.totalPhotoCount == 40)
        // 開発者メニューの「開くまでの時間を測る」が読む記録にも、最後の進み具合と束ねた人の枚数が入る
        #expect(recorder.peopleProgress?.scannedPhotoCount == 40)
        #expect(recorder.peoplePhotoCounts == [40])
    }

    /// まだ 1 人も決まっていない途中の結果は入れず、people は nil のまま (人のページが「顔を探しています」を出し続けるため)。
    /// 調べ終えて誰もいなければ空になる
    @Test func peopleStayNilUntilSomeoneIsFound() async {
        let released = Mutex(false)
        let detectedCount = Mutex(0)
        let scan = RecapPeopleScan()
        scan.start(
            photos: photos(count: 20), year: 2026, tuning: sequentialTuning,
            detectFaces: { _ in
                while detectedCount.withLock({ $0 }) >= 19, !released.withLock({ $0 }), !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                detectedCount.withLock { $0 += 1 }
                return []
            },
            photoFacesStore: PhotoFacesStore(fileURL: nil),
            loadFaceImage: { _ in nil },
            timingRecorder: nil
        )
        #expect(await waitUntil { scan.progress?.scannedPhotoCount == 19 })
        #expect(scan.people == nil)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.people == [])
    }

    /// 同じ写真と調整する値で start を呼び直しても調べ直さない (最初の画面が出直すたびに呼ぶため)
    @Test func startIsIdempotentForSameInput() async {
        let recorder = CallRecorder()
        let scan = RecapPeopleScan()
        for _ in 0..<2 {
            scan.start(
                photos: photos(count: 3), year: 2026, tuning: sequentialTuning,
                detectFaces: { identifier in
                    recorder.record(assetLocalIdentifier: identifier)
                    return [samePersonFace(assetLocalIdentifier: identifier)]
                },
                photoFacesStore: PhotoFacesStore(fileURL: nil),
                loadFaceImage: { _ in nil },
                timingRecorder: nil
            )
        }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.recorded.sorted() == ["p0", "p1", "p2"])
        #expect(scan.people == [RecapPerson(photoCount: 3, faceImage: nil)])
    }

    /// 調べ終えた回に調べ損ねた写真 (detectFaces が投げた写真) があった時は、同じ写真で start を呼び直すとその写真だけを調べ直す
    /// (写真の読み出しの一時的な失敗で、その写真の人が欠けたままにしないため)。調べ損ねた写真が無くなった後の start は調べ直さない
    @Test func startRetriesOnlyFailedPhotosAfterFinishing() async {
        let recorder = CallRecorder()
        let failsP1 = Mutex(true)
        var isFinishedRightAfterEachStart: [Bool] = []
        let store = PhotoFacesStore(fileURL: nil)
        let scan = RecapPeopleScan()
        for _ in 0..<3 {
            scan.start(
                photos: photos(count: 3), year: 2026, tuning: sequentialTuning,
                detectFaces: { identifier in
                    try await store.faces(assetLocalIdentifier: identifier) { identifier in
                        recorder.record(assetLocalIdentifier: identifier)
                        if identifier == "p1", failsP1.withLock({ $0 }) {
                            throw CocoaError(.fileReadUnknown)
                        }
                        return [self.samePersonFace(assetLocalIdentifier: identifier)]
                    }
                },
                photoFacesStore: store,
                loadFaceImage: { sampleRecapFaceImage(face: $0) },
                timingRecorder: nil
            )
            isFinishedRightAfterEachStart.append(scan.isFinished)
            #expect(await waitUntil { scan.isFinished })
            failsP1.withLock { $0 = false }
        }
        #expect(recorder.recorded.sorted() == ["p0", "p1", "p1", "p2"])
        #expect(scan.progress?.failedPhotoCount == 0)
        #expect(scan.people?.map(\.photoCount) == [3])
        // 1 回目と 2 回目 (調べ損ねた写真がある) の start は調べ始め、3 回目の start は調べ終えたまま何もしない
        #expect(isFinishedRightAfterEachStart == [false, false, true])
    }

    /// 調べ終えた回に切り抜きを読めなかった人がいた時は、同じ写真で start を呼び直すと、顔は調べ直さずに切り抜きを読み直す
    /// (写真の読み出しの一時的な失敗で、丸を色で塗ったままにしないため)。全員の切り抜きを読めた後の start は読み直さない
    @Test func startRetriesMissingFaceImagesAfterFinishing() async {
        let recorder = CallRecorder()
        let failsFaceImage = Mutex(true)
        let loadCount = Mutex(0)
        var loadCountsAfterEachStart: [Int] = []
        let store = PhotoFacesStore(fileURL: nil)
        let scan = RecapPeopleScan()
        for _ in 0..<3 {
            scan.start(
                photos: photos(count: 3), year: 2026, tuning: sequentialTuning,
                detectFaces: { identifier in
                    try await store.faces(assetLocalIdentifier: identifier) { identifier in
                        recorder.record(assetLocalIdentifier: identifier)
                        return [self.samePersonFace(assetLocalIdentifier: identifier)]
                    }
                },
                photoFacesStore: store,
                loadFaceImage: { face in
                    loadCount.withLock { $0 += 1 }
                    return failsFaceImage.withLock { $0 } ? nil : sampleRecapFaceImage(face: face)
                },
                timingRecorder: nil
            )
            #expect(await waitUntil { scan.isFinished })
            loadCountsAfterEachStart.append(loadCount.withLock { $0 })
            failsFaceImage.withLock { $0 = false }
        }
        #expect(recorder.recorded.sorted() == ["p0", "p1", "p2"])
        #expect(scan.people?.map(\.photoCount) == [3])
        #expect(scan.people?.first?.faceImage != nil)
        // 2 回目の start は切り抜きを読み直し、3 回目の start は読まない (1 秒ごとの束ね直しが挟まった回は、その回の中で読む数が増える)
        #expect(loadCountsAfterEachStart[1] > loadCountsAfterEachStart[0])
        #expect(loadCountsAfterEachStart[2] == loadCountsAfterEachStart[1])
    }

    /// 同じ写真で調べ直している間 (切り抜きを読み直している間) は、人のページに前に調べ終えた結果を出したままにし、調べ終えた時に置き換える
    /// (開くたびに人のページが「探している」表示から並び直さないため)
    @Test func startKeepsFinishedPeopleWhileRetrying() async {
        let failsFaceImage = Mutex(true)
        let blocksFaceImage = Mutex(false)
        let loadCount = Mutex(0)
        let store = PhotoFacesStore(fileURL: nil)
        let scan = RecapPeopleScan()
        let start = {
            scan.start(
                photos: self.photos(count: 3), year: 2026, tuning: self.sequentialTuning,
                detectFaces: { identifier in
                    try await store.faces(assetLocalIdentifier: identifier) { identifier in [self.samePersonFace(assetLocalIdentifier: identifier)] }
                },
                photoFacesStore: store,
                loadFaceImage: { face in
                    loadCount.withLock { $0 += 1 }
                    while blocksFaceImage.withLock({ $0 }) {
                        try? await Task.sleep(for: .milliseconds(10))
                    }
                    return failsFaceImage.withLock { $0 } ? nil : sampleRecapFaceImage(face: face)
                },
                timingRecorder: nil
            )
        }
        start()
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.people == [RecapPerson(photoCount: 3, faceImage: nil)])

        failsFaceImage.withLock { $0 = false }
        blocksFaceImage.withLock { $0 = true }
        loadCount.withLock { $0 = 0 }
        start()
        #expect(await waitUntil { loadCount.withLock { $0 } > 0 })
        #expect(!scan.isFinished)
        #expect(scan.people == [RecapPerson(photoCount: 3, faceImage: nil)])

        blocksFaceImage.withLock { $0 = false }
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.people?.map(\.photoCount) == [3])
        #expect(scan.people?.first?.faceImage != nil)
    }

    /// 調べ終えて誰もいなかった回に調べ損ねた写真があった時は、同じ写真で start を呼び直すと、調べ終えた空の結果を残さず people を nil に戻す
    /// (調べ直している間に人のページが「顔が見つからなかった」を出し続けず、「顔を探しています」と途中の結果を出すため。前に調べ終えた人を残す側は startKeepsFinishedPeopleWhileRetrying)
    @Test func startDoesNotKeepEmptyFinishedPeopleWhileRetrying() async {
        let failsP0 = Mutex(true)
        let blocksP0 = Mutex(false)
        let store = PhotoFacesStore(fileURL: nil)
        let scan = RecapPeopleScan()
        let start = {
            scan.start(
                photos: self.photos(count: 3), year: 2026, tuning: self.sequentialTuning,
                detectFaces: { identifier in
                    try await store.faces(assetLocalIdentifier: identifier) { identifier in
                        guard identifier == "p0" else { return [] }
                        while blocksP0.withLock({ $0 }) {
                            try? await Task.sleep(for: .milliseconds(10))
                        }
                        if failsP0.withLock({ $0 }) {
                            throw CocoaError(.fileReadUnknown)
                        }
                        return [self.samePersonFace(assetLocalIdentifier: identifier)]
                    }
                },
                photoFacesStore: store,
                loadFaceImage: { _ in nil },
                timingRecorder: nil
            )
        }
        start()
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.people == [])
        #expect(scan.progress?.failedPhotoCount == 1)

        failsP0.withLock { $0 = false }
        blocksP0.withLock { $0 = true }
        start()
        #expect(!scan.isFinished)
        #expect(scan.people == nil)

        blocksP0.withLock { $0 = false }
        #expect(await waitUntil { scan.isFinished })
        #expect(scan.progress?.failedPhotoCount == 0)
    }

    /// 調整する値が変わったら、前の結果を消して調べ直す (開発者メニューで値を変えた時に、前の値の人を残さないため)
    @Test func startWithChangedTuningRescans() async {
        let scan = RecapPeopleScan()
        var tuning = sequentialTuning
        for minimumPersonPhotoCount in [2, 3] {
            tuning.minimumPersonPhotoCount = minimumPersonPhotoCount
            scan.start(
                photos: photos(count: 2), year: 2026, tuning: tuning,
                detectFaces: { identifier in [samePersonFace(assetLocalIdentifier: identifier)] },
                photoFacesStore: PhotoFacesStore(fileURL: nil),
                loadFaceImage: { _ in nil },
                timingRecorder: nil
            )
            #expect(scan.people == nil)
            #expect(!scan.isFinished)
            #expect(await waitUntil { scan.isFinished })
        }
        // 2 枚の人は、最少の枚数 3 では出ない
        #expect(scan.people == [])
    }

    /// 調べ終える前に stop すると取り消し、同じ写真でもう一度 start すると調べ直す。調べ終えた後の stop は結果を残し、次の start でも調べ直さない
    @Test func stopCancelsOnlyUnfinishedScan() async {
        let recorder = CallRecorder()
        let released = Mutex(false)
        let scan = RecapPeopleScan()
        let start = {
            scan.start(
                photos: self.photos(count: 2), year: 2026, tuning: self.sequentialTuning,
                detectFaces: { identifier in
                    recorder.record(assetLocalIdentifier: identifier)
                    while !released.withLock({ $0 }), !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(10))
                    }
                    return [self.samePersonFace(assetLocalIdentifier: identifier)]
                },
                photoFacesStore: PhotoFacesStore(fileURL: nil),
                loadFaceImage: { _ in nil },
                timingRecorder: nil
            )
        }
        start()
        #expect(await waitUntil { !recorder.recorded.isEmpty })
        scan.stop()
        released.withLock { $0 = true }
        start()
        #expect(await waitUntil { scan.isFinished })
        // 取り消した回の 1 枚目と、調べ直した回の 2 枚
        #expect(recorder.recorded == ["p0", "p0", "p1"])
        scan.stop()
        start()
        #expect(scan.isFinished)
        #expect(recorder.recorded.count == 3)
        // 最少の枚数 (RecapTuning.standard の 3) に満たないため人はいない
        #expect(scan.people == [])
    }

    /// 調べ終えた時に顔を保存し、次にアプリを開いた時 (同じファイルの新しい置き場と新しい RecapPeopleScan) は写真を読み直さずに同じ人を出す
    @Test func savedFacesSkipScanningAfterRelaunch() async throws {
        let fileURL = FileManager.default.temporaryDirectory.appending(path: "RecapPeopleScanTests-\(UUID().uuidString)/faces.plist", directoryHint: .notDirectory)
        let recorder = CallRecorder()
        for _ in 0..<2 {
            let store = PhotoFacesStore(fileURL: fileURL)
            let scan = RecapPeopleScan()
            scan.start(
                photos: photos(count: 3), year: 2026, tuning: sequentialTuning,
                detectFaces: { identifier in
                    (try? await store.faces(assetLocalIdentifier: identifier) { identifier in
                        recorder.record(assetLocalIdentifier: identifier)
                        return [self.samePersonFace(assetLocalIdentifier: identifier)]
                    }) ?? []
                },
                photoFacesStore: store,
                loadFaceImage: { _ in nil },
                timingRecorder: nil
            )
            #expect(await waitUntil { scan.isFinished })
            #expect(scan.people == [RecapPerson(photoCount: 3, faceImage: nil)])
        }
        #expect(recorder.recorded.sorted() == ["p0", "p1", "p2"])
    }

    /// 調べている間も photoFacesSaveIntervalPhotoCount 枚を調べるごとに保存する (アプリが途中で終わっても、次に開いた時に調べ直す枚数を減らすため)。
    /// その枚数を調べ終えた後の 1 枚を調べ始めた所で、調べ終える前にファイルができているかを見る
    @Test func facesAreSavedWhileScanning() async {
        let fileURL = FileManager.default.temporaryDirectory.appending(path: "RecapPeopleScanTests-\(UUID().uuidString)/faces.plist", directoryHint: .notDirectory)
        let store = PhotoFacesStore(fileURL: fileURL)
        let detectedCount = Mutex(0)
        let savedBeforeFinishing = Mutex<Bool?>(nil)
        let scan = RecapPeopleScan()
        scan.start(
            photos: (0...photoFacesSaveIntervalPhotoCount).map { index in
                LibraryPhoto(
                    localIdentifier: "p\(index)",
                    creationDate: recapCalendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12, minute: index))!,
                    isFavorite: false,
                    isScreenshot: false
                )
            },
            year: 2026, tuning: sequentialTuning,
            detectFaces: { identifier in
                (try? await store.faces(assetLocalIdentifier: identifier) { identifier in
                    if detectedCount.withLock({ count in
                        count += 1
                        return count
                    }) == photoFacesSaveIntervalPhotoCount + 1 {
                        let deadline = ContinuousClock.now + .seconds(5)
                        while !FileManager.default.fileExists(atPath: fileURL.path()), ContinuousClock.now < deadline {
                            try? await Task.sleep(for: .milliseconds(10))
                        }
                        savedBeforeFinishing.withLock { $0 = FileManager.default.fileExists(atPath: fileURL.path()) }
                    }
                    return []
                }) ?? []
            },
            photoFacesStore: store,
            loadFaceImage: { _ in nil },
            timingRecorder: nil
        )
        #expect(await waitUntil { scan.isFinished })
        #expect(savedBeforeFinishing.withLock { $0 } == true)
    }

    /// 裏で調べ続ける時間のもらい方と返し方を記録する見本 (RecapPeopleScan の init に渡す)。もらった時間の識別子は 1 から順に振る
    private final class BackgroundTimeRecorder: Sendable {
        /// 時間を頼んだ回数
        let requestedCount = Mutex(0)
        /// 返した時間の識別子 (返した順)
        let returnedIdentifiers = Mutex<[UIBackgroundTaskIdentifier]>([])
        /// 最後に頼んだ時に渡された、時間が尽きた時に呼ぶ処理
        let expiration = Mutex<(@MainActor @Sendable () -> Void)?>(nil)
        /// 端末が低電力モードか (テストの途中で切り替える)
        let isLowPowerMode = Mutex(false)

        /// lowPowerMode (低電力モードか) の端末で、この見本でもらい・返す RecapPeopleScan
        @MainActor func scan(lowPowerMode: Bool) -> RecapPeopleScan {
            isLowPowerMode.withLock { $0 = lowPowerMode }
            return RecapPeopleScan(
                isLowPowerModeEnabled: { [self] in isLowPowerMode.withLock { $0 } },
                requestBackgroundTime: { [self] expiration in
                    self.expiration.withLock { $0 = expiration }
                    return UIBackgroundTaskIdentifier(
                        rawValue: requestedCount.withLock { count in
                            count += 1
                            return count
                        })
                },
                returnBackgroundTime: { [self] identifier in returnedIdentifiers.withLock { $0.append(identifier) } }
            )
        }
    }

    /// scan に、顔の無い 3 枚の写真を調べ始めさせる。detectFaces は isReleased が true を返すまで返さない
    /// (Mutex は複製できず、引数で受けて逃げるクロージャに入れられないため、読み方を関数で受ける)
    private func startThreePhotos(scan: RecapPeopleScan, isReleased: @escaping @Sendable () -> Bool) {
        scan.start(
            photos: photos(count: 3), year: 2026, tuning: sequentialTuning,
            detectFaces: { _ in
                while !isReleased(), !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                return []
            },
            photoFacesStore: PhotoFacesStore(fileURL: nil),
            loadFaceImage: { _ in nil },
            timingRecorder: nil
        )
    }

    /// 低電力モードでない時は、調べ始める時に裏で調べ続ける時間を OS に 1 回頼み、調べ終えた時にその時間を返す
    @Test func backgroundTimeIsRequestedAndReturnedWhenNotLowPowerMode() async {
        let recorder = BackgroundTimeRecorder()
        let released = Mutex(false)
        let scan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: scan, isReleased: { released.withLock { $0 } })
        #expect(recorder.requestedCount.withLock { $0 } == 1)
        #expect(recorder.returnedIdentifiers.withLock { $0 }.isEmpty)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
    }

    /// 低電力モードの時は、裏で調べ続ける時間を OS に頼まない (返すこともない)。前に出ている間は調べ終える
    @Test func backgroundTimeIsNotRequestedInLowPowerMode() async {
        let recorder = BackgroundTimeRecorder()
        let scan = recorder.scan(lowPowerMode: true)
        startThreePhotos(scan: scan, isReleased: { true })
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.requestedCount.withLock { $0 } == 0)
        #expect(recorder.returnedIdentifiers.withLock { $0 }.isEmpty)
    }

    /// OS がくれた時間が尽きた時はその時間を返し、調べている処理は取り消さない (前に戻った時に続きから進むため)。
    /// その後に調べ終えても、同じ時間を 2 回返さない
    @Test func expiredBackgroundTimeIsReturnedOnceWithoutCancelling() async {
        let recorder = BackgroundTimeRecorder()
        let released = Mutex(false)
        let scan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: scan, isReleased: { released.withLock { $0 } })
        recorder.expiration.withLock { $0 }?()
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
    }

    /// 調べ始めた後に低電力モードにされた時は、裏で調べ続ける時間をその時に返し、調べている処理は取り消さずに調べ終える (同じ時間を 2 回返さない)。
    /// 低電力モードでない間に呼んでも返さない
    @Test func backgroundTimeIsReturnedWhenLowPowerModeIsTurnedOn() async {
        let recorder = BackgroundTimeRecorder()
        let released = Mutex(false)
        let scan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: scan, isReleased: { released.withLock { $0 } })
        scan.refreshBackgroundTime()
        #expect(recorder.returnedIdentifiers.withLock { $0 }.isEmpty)
        #expect(recorder.requestedCount.withLock { $0 } == 1)
        recorder.isLowPowerMode.withLock { $0 = true }
        scan.refreshBackgroundTime()
        scan.refreshBackgroundTime()
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
        #expect(recorder.requestedCount.withLock { $0 } == 1)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
    }

    /// OS がくれた時間が尽きた後に前に戻った時 (refreshBackgroundTime) は、調べ終えていなければ時間を頼み直す (2 回目に裏に回った時も OS が許す間は調べ続けるため)。
    /// もらっている間に何度呼んでも頼み直さず、調べ終えた時に頼み直した時間を返す
    @Test func backgroundTimeIsRequestedAgainAfterExpiration() async {
        let recorder = BackgroundTimeRecorder()
        let released = Mutex(false)
        let scan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: scan, isReleased: { released.withLock { $0 } })
        recorder.expiration.withLock { $0 }?()
        scan.refreshBackgroundTime()
        scan.refreshBackgroundTime()
        #expect(recorder.requestedCount.withLock { $0 } == 2)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1), UIBackgroundTaskIdentifier(rawValue: 2)])
    }

    /// 低電力モードで調べ始めた後に低電力モードを切った時は、裏で調べ続ける時間を頼む
    @Test func backgroundTimeIsRequestedWhenLowPowerModeIsTurnedOff() async {
        let recorder = BackgroundTimeRecorder()
        let released = Mutex(false)
        let scan = recorder.scan(lowPowerMode: true)
        startThreePhotos(scan: scan, isReleased: { released.withLock { $0 } })
        scan.refreshBackgroundTime()
        #expect(recorder.requestedCount.withLock { $0 } == 0)
        recorder.isLowPowerMode.withLock { $0 = false }
        scan.refreshBackgroundTime()
        #expect(recorder.requestedCount.withLock { $0 } == 1)
        released.withLock { $0 = true }
        #expect(await waitUntil { scan.isFinished })
        #expect(recorder.returnedIdentifiers.withLock { $0 } == [UIBackgroundTaskIdentifier(rawValue: 1)])
    }

    /// 調べ終えた後と、stop で止めた後は、前に戻っても (refreshBackgroundTime) 裏で調べ続ける時間を頼まない (裏で進める処理が無いため)
    @Test func backgroundTimeIsNotRequestedAfterFinishingOrStopping() async {
        let recorder = BackgroundTimeRecorder()
        let finishedScan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: finishedScan, isReleased: { true })
        #expect(await waitUntil { finishedScan.isFinished })
        finishedScan.refreshBackgroundTime()
        #expect(recorder.requestedCount.withLock { $0 } == 1)

        let stoppedScan = recorder.scan(lowPowerMode: false)
        startThreePhotos(scan: stoppedScan, isReleased: { false })
        stoppedScan.stop()
        stoppedScan.refreshBackgroundTime()
        #expect(recorder.requestedCount.withLock { $0 } == 2)
    }
}
