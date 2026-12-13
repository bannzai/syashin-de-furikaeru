import CoreGraphics
import CryptoKit
import Foundation
import Photos
import Testing

@testable import SyashinDeFurikaeru

/// 人のページが出るまでと、全部の写真の顔を調べ終えるまでを、simulator の写真ライブラリ (顔のある公開の写真とテスト用の写真) で測るテスト。
/// 測る workflow (.github/workflows/people-page-measurement.yml) が環境変数 PEOPLE_PAGE_MEASUREMENT を 1 にした時だけ動く (ふだんの単体テストでは写真ライブラリに 2 万枚を足さないため)。
/// 測った数字と、人のページの絵 (顔の丸は切り抜きを使わずに色で塗る) を一時フォルダの people-page-measurement に書き、workflow が artifact に上げる。写真と顔の数値は書かない
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PEOPLE_PAGE_MEASUREMENT"] == "1"))
struct PeoplePageMeasurementTests {
    /// 顔のある公開の写真を写真ライブラリに足し、残りを今年の写真が PEOPLE_PAGE_MEASUREMENT_PHOTO_COUNT 枚になるまでテスト用の写真 (顔の無い 512 × 384 の写真) で埋める。
    /// 顔のある写真は、環境変数 PEOPLE_PAGE_MEASUREMENT_FACE_PHOTOS のディレクトリ (workflow が runner に取った写真) の JPEG を、PEOPLE_PAGE_MEASUREMENT_FACE_COPIES 回ずつ足す。
    /// 冪等でない: もう一度流すと、顔のある写真を重ねて足す (workflow が毎回新しい simulator で 1 回だけ流すため)
    @Test func addsMeasurementPhotos() async throws {
        let environment = ProcessInfo.processInfo.environment
        let targetPhotoCount = try #require(environment["PEOPLE_PAGE_MEASUREMENT_PHOTO_COUNT"].flatMap(Int.init))
        let year = recapCalendar.component(.year, from: .now)
        try await addFacePhotos(
            directory: URL(filePath: try #require(environment["PEOPLE_PAGE_MEASUREMENT_FACE_PHOTOS"]), directoryHint: .isDirectory),
            copyCount: try #require(environment["PEOPLE_PAGE_MEASUREMENT_FACE_COPIES"].flatMap(Int.init)),
            year: year)
        let photoCount = await PhotoKitLibrary().photos(year: year, calendar: recapCalendar).count
        try await addTestPhotos(
            set: .many,
            targetCount: testPhotoCount(set: .many) + max(targetPhotoCount - photoCount, 0),
            year: year,
            now: .now,
            calendar: recapCalendar,
            // 200: 開発者メニューの「テスト用の写真」と同じ、1 回の変更で足す枚数
            batchSize: 200,
            onProgress: { _ in }
        )
        #expect(await PhotoKitLibrary().photos(year: year, calendar: recapCalendar).count >= targetPhotoCount)
    }

    /// directory の JPEG を copyCount 回ずつ、撮った日時を year 年の 1 月 1 日から今日の 0 時までに等しい間隔で散らして写真ライブラリに足す。
    /// 並びはファイル名の MD5 の順に混ぜる (写真のファイル名は人ごとに並んでおり、そのままでは同じ人の写真が同じ時期に固まるため)
    private func addFacePhotos(directory: URL, copyCount: Int, year: Int) async throws {
        // MD5 は混ぜる順を決めるためだけに使い、安全のためには使わない
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jpg" }
            .sorted { Insecure.MD5.hash(data: Data($0.lastPathComponent.utf8)).description < Insecure.MD5.hash(data: Data($1.lastPathComponent.utf8)).description }
        try #require(!urls.isEmpty)
        let yearStart = try #require(recapCalendar.date(from: DateComponents(year: year, month: 1, day: 1)))
        let rangeSeconds = recapCalendar.startOfDay(for: .now).timeIntervalSince(yearStart)
        let photoCount = urls.count * copyCount
        // 200: テスト用の写真と同じ、1 回の変更で足す枚数
        for batchStart in stride(from: 0, to: photoCount, by: 200) {
            // @Sendable: 写真ライブラリは変更の処理を自分のキューで呼ぶため。付けないとメインアクターの処理として扱われ、呼ばれた時にテストのプロセスが落ちる
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                for index in batchStart..<min(batchStart + 200, photoCount) {
                    let request = PHAssetCreationRequest.forAsset()
                    request.addResource(with: .photo, fileURL: urls[index % urls.count], options: nil)
                    // 0.5: 間の真ん中の時刻にする (1 月 1 日の 0 時ちょうどを避ける)
                    request.creationDate = yearStart.addingTimeInterval(rangeSeconds * (Double(index) + 0.5) / Double(photoCount))
                }
            }
        }
    }

    /// アプリと同じ RecapPeopleScan で、今年の写真の顔を調べ始めてから、人のページに 1 人目が出るまでと、全部を調べ終えるまでを測る。
    /// 同じ保存先を読み直した RecapPeopleScan でもう一度測り、アプリを開き直した時 (調べた結果を保存した後) の秒数にする。
    /// 顔があるかを先に見る画像の長辺は環境変数 PEOPLE_PAGE_MEASUREMENT_GATE 、同時に調べる写真の数は PEOPLE_PAGE_MEASUREMENT_CONCURRENCY (どちらも無い時は RecapTuning.standard の値)、結果のファイル名は PEOPLE_PAGE_MEASUREMENT_LABEL で決める
    @Test func measuresPeopleScan() async throws {
        let environment = ProcessInfo.processInfo.environment
        // アプリの最初の画面が同時に顔を調べていないこと (SyashinDeFurikaeruApp が最初の画面を出さない条件) を確かめる
        #expect(environment["XCTestConfigurationFilePath"] != nil)
        var tuning = RecapTuning.standard
        tuning.faceGateLongEdgePixels = environment["PEOPLE_PAGE_MEASUREMENT_GATE"].flatMap(Int.init) ?? tuning.faceGateLongEdgePixels
        tuning.concurrentScanCount = environment["PEOPLE_PAGE_MEASUREMENT_CONCURRENCY"].flatMap(Int.init) ?? tuning.concurrentScanCount
        let label = environment["PEOPLE_PAGE_MEASUREMENT_LABEL"] ?? "after-gate\(tuning.faceGateLongEdgePixels)"
        let directory = FileManager.default.temporaryDirectory.appending(path: "people-page-measurement")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storeURL = directory.appending(path: "faces-\(label).plist")
        // 前の回の保存を消し、最初の回は何も覚えていない (アプリを入れて初めて開いた) 状態から測る
        try? FileManager.default.removeItem(at: storeURL)
        let year = recapCalendar.component(.year, from: .now)
        let photos = await PhotoKitLibrary().photos(year: year, calendar: recapCalendar)
        var runs: [PeopleScanMeasurement] = []
        for (index, run) in ["first", "relaunch"].enumerated() {
            runs.append(
                try await measurePeopleScan(
                    photos: photos, year: year, tuning: tuning, store: PhotoFacesStore(fileURL: storeURL), directory: directory, fileName: "\(label)-\(run)",
                    // 開き直した回は、最初の回が保存した結果を読む。読めているかは、調べた写真が 1 枚も読み直されないことで見る
                    expectsNoImageLoads: index == 1
                ))
        }
        try JSONEncoder().encode(
            PeopleScanMeasurementResult(
                label: label, faceGateLongEdgePixels: tuning.faceGateLongEdgePixels, concurrentScanCount: tuning.concurrentScanCount, photoCount: photos.count,
                storeFileBytes: (try? storeURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0, runs: runs)
        ).write(to: directory.appending(path: "result-\(label).json"), options: .atomic)
        #expect(runs.allSatisfy { $0.firstPeopleSeconds != nil })
    }

    /// store を使う RecapPeopleScan で photos の顔を調べ、1 人目が出るまでと調べ終えるまでの秒数・写真 1 枚ごとの段の秒数・人のページの絵を返す。
    /// 人のページの絵は、1 人目が出た時と調べ終えた時の人を、顔の切り抜きを使わずに (丸を色で塗って) directory に fileName の名前で書く。
    /// expectsNoImageLoads の時は、写真を 1 枚も読まなかったことを確かめる
    private func measurePeopleScan(
        photos: [LibraryPhoto], year: Int, tuning: RecapTuning, store: PhotoFacesStore, directory: URL, fileName: String, expectsNoImageLoads: Bool
    ) async throws -> PeopleScanMeasurement {
        let recorder = RecapTimingRecorder()
        recorder.start()
        let scan = RecapPeopleScan()
        let clock = ContinuousClock()
        let startedAt = clock.now
        scan.start(
            photos: photos,
            year: year,
            tuning: tuning,
            detectFaces: { assetLocalIdentifier, gateLongEdgePixels in
                try await libraryPhotoFaces(
                    assetLocalIdentifier: assetLocalIdentifier, gateLongEdgePixels: gateLongEdgePixels, model: RecapSources.faceModel, store: store,
                    loadImage: { try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1) },
                    loadThumbnail: { try await loadPhotoThumbnail(localIdentifier: $0, longEdgePixels: $1) },
                    timingRecorder: recorder)
            },
            photoFacesStore: store,
            loadFaceImage: { _ in nil },
            timingRecorder: recorder
        )
        var firstPeople: (seconds: Double, people: [RecapPerson], scannedPhotoCount: Int)?
        var nextPrintedPhotoCount = 100
        while !scan.isFinished {
            if let progress = scan.progress, progress.scannedPhotoCount >= nextPrintedPhotoCount {
                // 途中で打ち切られた時に、遅いのか止まっているのかをログから見分けるため、100 枚ごとに書く
                FileHandle.standardError.write(Data("people-page-progress \(fileName) \(progress.scannedPhotoCount) \((clock.now - startedAt).seconds)\n".utf8))
                nextPrintedPhotoCount = (progress.scannedPhotoCount / 100 + 1) * 100
            }
            if firstPeople == nil, let people = scan.people {
                firstPeople = ((clock.now - startedAt).seconds, people, scan.progress?.scannedPhotoCount ?? 0)
            }
            // 0.05 秒: 1 人目が出た時刻を測る細かさ。全部を調べ終えるまでの数百秒に比べて十分に短い
            try await Task.sleep(for: .milliseconds(50))
        }
        let finishedSeconds = (clock.now - startedAt).seconds
        let finalPeople = scan.people ?? []
        firstPeople = firstPeople ?? (finishedSeconds, finalPeople, photos.count)
        for (stage, people) in [("first-people", firstPeople?.people ?? []), ("final", finalPeople)] {
            _ = try writeRecapPageImage(
                page: PeoplePage(people: people.map { RecapPerson(photoCount: $0.photoCount, faceImage: nil) }),
                tuning: .standard, directory: directory, fileName: "people-page-\(fileName)-\(stage).png")
        }
        let stageTimings = recapStageTimings(intervals: recorder.snapshot.intervals)
        if expectsNoImageLoads {
            #expect(!stageTimings.contains { $0.stage == .faceImage || $0.stage == .faceGateImage })
        }
        return PeopleScanMeasurement(
            firstPeopleSeconds: firstPeople?.seconds,
            firstPeoplePhotoCounts: firstPeople?.people.map(\.photoCount) ?? [],
            firstPeopleScannedPhotoCount: firstPeople?.scannedPhotoCount ?? 0,
            finishedSeconds: finishedSeconds,
            finalPeoplePhotoCounts: finalPeople.map(\.photoCount),
            scannedPhotoCount: scan.progress?.scannedPhotoCount ?? 0,
            failedPhotoCount: scan.progress?.failedPhotoCount ?? 0,
            stages: stageTimings.map { PeopleScanStageMeasurement(stage: $0.stage.rawValue, count: $0.count, totalSeconds: $0.totalSeconds, wallSeconds: $0.wallSeconds) }
        )
    }
}

/// 1 回の測定 (measuresPeopleScan の 1 つの長辺) の結果。workflow が artifact に上げる JSON の形
nonisolated struct PeopleScanMeasurementResult: Codable {
    /// 測り方の名前 (結果のファイル名に使う)
    let label: String
    /// 顔があるかを先に見る画像の長辺 (0 は先に見ない)
    let faceGateLongEdgePixels: Int
    /// 同時に調べた写真の数
    let concurrentScanCount: Int
    /// 今年の写真の枚数
    let photoCount: Int
    /// 調べ終えた後の、顔を調べた結果の保存ファイルの大きさ (バイト)
    let storeFileBytes: Int
    /// 最初に調べた回と、開き直した回
    let runs: [PeopleScanMeasurement]
}

/// RecapPeopleScan で 1 回調べた時の秒数と人
nonisolated struct PeopleScanMeasurement: Codable {
    /// 調べ始めてから、人のページに 1 人目が出るまでの秒数。最後まで誰も出なかった時は調べ終えるまでの秒数
    let firstPeopleSeconds: Double?
    /// 1 人目が出た時の、人ごとの写真の枚数
    let firstPeoplePhotoCounts: [Int]
    /// 1 人目が出た時に調べ終えていた写真の枚数
    let firstPeopleScannedPhotoCount: Int
    /// 調べ始めてから、全部を調べ終えるまでの秒数
    let finishedSeconds: Double
    /// 調べ終えた時の、人ごとの写真の枚数
    let finalPeoplePhotoCounts: [Int]
    /// 調べ終えた写真の枚数
    let scannedPhotoCount: Int
    /// 調べられなかった写真の枚数
    let failedPhotoCount: Int
    /// 写真 1 枚ごとの段 (RecapStage) の回数と秒数
    let stages: [PeopleScanStageMeasurement]
}

/// 1 つの段の、回数と秒数の合計と、段が動いていた時間 (重なりを 1 回と数える)
nonisolated struct PeopleScanStageMeasurement: Codable {
    /// 段の名前 (RecapStage の rawValue)
    let stage: String
    /// 段が動いた回数
    let count: Int
    /// 段の秒数の合計
    let totalSeconds: Double
    /// 段が動いていた時間 (同時に動いた分を重ねて数えない)
    let wallSeconds: Double
}

extension Duration {
    /// 秒 (小数)
    nonisolated fileprivate var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
