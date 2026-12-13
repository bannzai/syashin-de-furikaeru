// 直す前 (issue #110 の前の main) のアプリで、全部の写真の顔を調べ終えるまでを測るテスト。
// このリポジトリのテストのターゲットには入れず、測る workflow (.github/workflows/people-page-measurement.yml) が直す前の main を取り出した場所の
// SyashinDeFurikaeruTests/ に写してから動かす (直す前の main の関数の形 (loadRecapPeople・libraryPhotoFaces) に合わせて書いているため)。
// 直す前は全部を調べ終えてから人を束ねて人のページに出すため、1 人目が出るまでの秒数は全部を調べ終えるまでの秒数と同じになる。
// 測った数字と人ごとの写真の枚数だけを一時フォルダの people-page-measurement に書く。写真と顔の数値は書かない
import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 直す前のアプリの、顔を調べ終えるまでの測定。環境変数 PEOPLE_PAGE_MEASUREMENT が 1 の時だけ動く
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PEOPLE_PAGE_MEASUREMENT"] == "1"))
struct BeforePeoplePageMeasurementTests {
    /// 直す前のアプリと同じ loadRecapPeople と libraryPhotoFaces で今年の写真の顔を調べ、調べ終えるまでの秒数と、写真を読む秒数と顔を調べる秒数の合計を測る。
    /// 結果のファイル名は環境変数 PEOPLE_PAGE_MEASUREMENT_LABEL、同時に調べる写真の数は PEOPLE_PAGE_MEASUREMENT_CONCURRENCY (無い時は RecapTuning.standard の値) で決める
    @Test func measuresPeopleScanBeforeIssue110() async throws {
        let environment = ProcessInfo.processInfo.environment
        let label = environment["PEOPLE_PAGE_MEASUREMENT_LABEL"] ?? "before"
        var tuning = RecapTuning.standard
        tuning.concurrentScanCount = environment["PEOPLE_PAGE_MEASUREMENT_CONCURRENCY"].flatMap(Int.init) ?? tuning.concurrentScanCount
        let directory = FileManager.default.temporaryDirectory.appending(path: "people-page-measurement")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let year = recapCalendar.component(.year, from: .now)
        let photos = await PhotoKitLibrary().photos(year: year, calendar: recapCalendar)
        // 写真ごとの、写真を読む秒数と、読むのを含めて顔を調べ終えるまでの秒数の合計と回数
        let totals = Mutex((loadSeconds: 0.0, loadCount: 0, detectSeconds: 0.0, detectCount: 0))
        let memory = PhotoMemory<[DetectedFace]>()
        let clock = ContinuousClock()
        let startedAt = clock.now
        let people = await loadRecapPeople(
            photos: photos,
            year: year,
            calendar: recapCalendar,
            tuning: tuning,
            detectFaces: { assetLocalIdentifier in
                let detectStartedAt = clock.now
                let faces = await libraryPhotoFaces(
                    assetLocalIdentifier: assetLocalIdentifier, model: RecapSources.faceModel, memory: memory,
                    loadImage: {
                        let loadStartedAt = clock.now
                        defer {
                            totals.withLock {
                                $0.loadSeconds += durationSeconds(duration: clock.now - loadStartedAt)
                                $0.loadCount += 1
                            }
                        }
                        return try await loadPhotoImage(localIdentifier: $0, longEdgePixels: $1)
                    })
                let detectCount = totals.withLock {
                    $0.detectSeconds += durationSeconds(duration: clock.now - detectStartedAt)
                    $0.detectCount += 1
                    return $0.detectCount
                }
                if detectCount.isMultiple(of: 100) {
                    // 途中で打ち切られた時に、遅いのか止まっているのかをログから見分けるため、100 枚ごとに書く
                    FileHandle.standardError.write(Data("people-page-progress \(label) \(detectCount) \(durationSeconds(duration: clock.now - startedAt))\n".utf8))
                }
                return faces
            },
            loadFaceImage: { _ in nil }
        )
        let measured = totals.withLock { $0 }
        // 全部を調べ終えた時刻 (finishedSeconds) は、loadRecapPeople が返った直後のこの式で読む
        try JSONSerialization.data(
            withJSONObject: [
                "label": label,
                "concurrentScanCount": tuning.concurrentScanCount,
                "photoCount": photos.count,
                "finishedSeconds": durationSeconds(duration: clock.now - startedAt),
                "finalPeoplePhotoCounts": people.map(\.photoCount),
                "loadSeconds": measured.loadSeconds,
                "loadCount": measured.loadCount,
                "detectSeconds": measured.detectSeconds,
                "detectCount": measured.detectCount,
            ] as [String: Any], options: [.prettyPrinted, .sortedKeys]
        ).write(to: directory.appending(path: "result-\(label).json"), options: .atomic)
        #expect(measured.detectCount == facePhotoAssetLocalIdentifiers(photos: photos, year: year, calendar: recapCalendar, limit: tuning.facePhotoLimit).count)
    }
}

/// duration の秒 (小数)
nonisolated func durationSeconds(duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
}
