import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 実測の画面が持つ状態 (PCCMeasurementSession) と、記録のファイルを書く処理 (writePCCMeasurementFile(record:directory:timeZone:)) のテスト
// 実測の記録はどのテストも同じパス (一時ディレクトリの pcc-<今日>.json) に書くため、並行に流さない
@Suite(.serialized) @MainActor struct PCCMeasurementSessionTests {
    /// startedAt に始めた、結果の無い記録
    private func record(startedAt: Date) -> PCCMeasurementRecord {
        PCCMeasurementRecord(
            startedAt: startedAt,
            usesSamplePhotos: false,
            usesSampleEvaluation: false,
            tuning: .standard,
            deviceModel: "iPhone17,1",
            osVersion: "27.0",
            results: []
        )
    }

    /// テストごとに新しく作る、空のディレクトリ
    private func emptyDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "PCCMeasurementSessionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func namesFileByStartDateInGivenTimeZone() throws {
        // 2026-12-06 08:30 (日本時間) = 2026-12-05 23:30 (GMT)
        let startedAt = try Date("2026-12-05T23:30:00Z", strategy: .iso8601)
        let directory = try emptyDirectory()
        #expect(
            try writePCCMeasurementFile(record: record(startedAt: startedAt), directory: directory, timeZone: try #require(TimeZone(identifier: "Asia/Tokyo"))).lastPathComponent
                == "pcc-2026-12-06.json"
        )
        #expect(
            try writePCCMeasurementFile(record: record(startedAt: startedAt), directory: directory, timeZone: try #require(TimeZone(identifier: "GMT"))).lastPathComponent
                == "pcc-2026-12-05.json"
        )
    }

    @Test func overwritesFileOfSameDay() throws {
        let directory = try emptyDirectory()
        let timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let second = PCCMeasurementRecord(
            startedAt: try Date("2026-12-06T02:00:00Z", strategy: .iso8601),
            usesSamplePhotos: true,
            usesSampleEvaluation: true,
            tuning: .standard,
            deviceModel: "iPhone17,1",
            osVersion: "27.0",
            results: []
        )
        #expect(try writePCCMeasurementFile(record: record(startedAt: try Date("2026-12-06T01:00:00Z", strategy: .iso8601)), directory: directory, timeZone: timeZone) == writePCCMeasurementFile(record: second, directory: directory, timeZone: timeZone))
        #expect(try Data(contentsOf: directory.appending(path: "pcc-2026-12-06.json")) == pccMeasurementJSON(record: second))
    }

    @Test func measuresSamplePhotosWithSampleEvaluationsAndWritesRecord() async throws {
        let session = PCCMeasurementSession()
        session.usesSamplePhotos = true
        session.usesSampleEvaluation = true
        await (try #require(session.start())).value
        #expect(session.end == .finished)
        #expect(!session.isRunning)
        #expect(!session.hasNoPhotosInRecapYear)
        #expect(session.candidateCount == currentRecapTuning().candidateCount)
        #expect(session.results.count == session.candidateCount)
        #expect(session.results.allSatisfy { $0.evaluation == samplePhotoEvaluationContent })
        #expect(session.pccAvailability == nil)
        #expect(session.exportErrorDescription == nil)
        let exportedData = try Data(contentsOf: try #require(session.exportFileURL))
        let exported = try #require(try JSONSerialization.jsonObject(with: exportedData) as? [String: Any])
        #expect(exported["usesSamplePhotos"] as? Bool == true && exported["usesSampleEvaluation"] as? Bool == true)
        #expect(try #require(exported["results"] as? [[String: Any]]).map { $0["order"] as? Int } == Array(1...session.candidateCount))
        // 書き出したファイルにも評価の中身が入らない (画面の上の結果には見本の評価がある)
        let exportedText = try #require(String(data: exportedData, encoding: .utf8))
        #expect(!exportedText.contains(samplePhotoEvaluationContent.awardTitle) && !exportedText.contains(samplePhotoEvaluationContent.comment))
    }

    @Test func doesNotStartAgainWhileRunning() async throws {
        let session = PCCMeasurementSession()
        session.usesSamplePhotos = true
        session.usesSampleEvaluation = true
        let task = try #require(session.start())
        #expect(session.start() == nil)
        await task.value
        // 2 回目の実測を待ってから終える (後のテストが読む記録のファイルを、このテストの実測が後から書き換えないため)
        await (try #require(session.start())).value
    }

    @Test func stopsWithoutRecordWhenPhotoAccessIsDenied() async throws {
        let session = PCCMeasurementSession(loadCandidatePhotoIdentifiers: { _, _ in nil })
        session.usesSampleEvaluation = true
        await (try #require(session.start())).value
        #expect(session.isPhotoAccessDenied)
        #expect(!session.isRunning)
        #expect(session.end == nil)
        #expect(session.exportFileURL == nil)
    }

    @Test func reportsNoPhotosInRecapYearWhenLibraryHasNone() async throws {
        let session = PCCMeasurementSession(loadCandidatePhotoIdentifiers: { _, _ in [] })
        session.usesSampleEvaluation = true
        await (try #require(session.start())).value
        #expect(session.hasNoPhotosInRecapYear)
        #expect(session.end == .finished)
        #expect(session.results.isEmpty)
        #expect(session.exportFileURL != nil)
    }

    @Test func isPhotoLibraryEmptyInRecapYearOnlyForEmptyLibraryWithPositiveCount() {
        #expect(isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: false, candidateCount: 50, photoIdentifiers: []))
        #expect(!isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: false, candidateCount: 50, photoIdentifiers: ["a"]))
        #expect(!isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: true, candidateCount: 50, photoIdentifiers: []))
        #expect(!isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: false, candidateCount: 0, photoIdentifiers: []))
        #expect(isPhotoLibraryEmptyInRecapYear(usesSamplePhotos: false, candidateCount: 1, photoIdentifiers: []))
    }

    @Test func stopEndsAsCancelledWithoutResults() async throws {
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let session = PCCMeasurementSession(
            loadCandidatePhotoIdentifiers: { _, _ in ["library-photo"] },
            loadLibraryPhotoImage: { _, _ in
                startedContinuation.yield()
                // やめる合図が届くまで待つ (やめる合図で CancellationError を投げる)
                try await Task.sleep(for: .seconds(60))
                return try sampleImage(sampleIdentifier: "library-photo", longEdgePixels: 1)
            }
        )
        session.usesSampleEvaluation = true
        let task = try #require(session.start())
        // 写真を読み始めた合図を 1 回待つ
        for await _ in started {
            break
        }
        session.stop()
        await task.value
        #expect(session.end == .cancelled)
        #expect(!session.isRunning)
        #expect(session.results.isEmpty)
        #expect(session.exportFileURL != nil)
    }

}
