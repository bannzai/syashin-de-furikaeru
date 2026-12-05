import Foundation
import Testing
@testable import SyashinDeFurikaeru

/// 年ごとの評価の保存・読み出し・削除 (YearEvaluationsStore) のテスト。どのテストも、テストごとに作った一時ディレクトリを置き場にする
struct YearEvaluationsStoreTests {
    /// このテストだけが使う一時ディレクトリ。まだ作っていない (保存した時に作られることも確かめるため)
    private let directory = FileManager.default.temporaryDirectory.appending(path: "YearEvaluationsStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// identifier の写真に score の点数が付いた評価を作る。evaluatedAt は小数の秒を含む時刻にし、保存と読み出しで秒未満が落ちないことも確かめる
    private func evaluation(identifier: String, score: Int, awardTitle: String = "賞", secondsAfterStart: TimeInterval = 0.123) -> PhotoEvaluation {
        PhotoEvaluation(
            assetLocalIdentifier: identifier,
            score: score,
            awardTitle: awardTitle,
            comment: "講評",
            evaluatedAt: Date(timeIntervalSince1970: 1_767_225_600 + secondsAfterStart)
        )
    }

    @Test func loadReturnsWhatWasAdded() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "first", score: 80), year: 2026)
        try await store.add(evaluation(identifier: "second", score: 40, secondsAfterStart: 5.5), year: 2026)

        #expect(
            try await store.load(year: 2026)
                == YearEvaluations(
                    year: 2026,
                    evaluations: [
                        evaluation(identifier: "first", score: 80),
                        evaluation(identifier: "second", score: 40, secondsAfterStart: 5.5),
                    ]
                )
        )
    }

    @Test func loadReadsFileWrittenByAnotherStoreInstance() async throws {
        try await YearEvaluationsStore(directory: directory).add(evaluation(identifier: "first", score: 80), year: 2026)

        #expect(try await YearEvaluationsStore(directory: directory).load(year: 2026).evaluations == [evaluation(identifier: "first", score: 80)])
    }

    @Test func addingSamePhotoTwiceKeepsOneRowWithNewerEvaluationInPlace() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "same", score: 10, awardTitle: "古い賞"), year: 2026)
        try await store.add(evaluation(identifier: "other", score: 50), year: 2026)
        try await store.add(evaluation(identifier: "same", score: 90, awardTitle: "新しい賞", secondsAfterStart: 60), year: 2026)

        #expect(
            try await store.load(year: 2026).evaluations == [
                evaluation(identifier: "same", score: 90, awardTitle: "新しい賞", secondsAfterStart: 60),
                evaluation(identifier: "other", score: 50),
            ]
        )
    }

    @Test func loadReturnsEmptyWhenNoFileForYear() async throws {
        #expect(try await YearEvaluationsStore(directory: directory).load(year: 2026) == YearEvaluations(year: 2026, evaluations: []))
    }

    @Test func loadThrowsForBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).load(year: 2026)
        }
    }

    @Test func addDoesNotOverwriteBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).add(evaluation(identifier: "first", score: 80), year: 2026)
        }
        #expect(try Data(contentsOf: directory.appending(path: "2026.json")) == Data("{ not json".utf8))
    }

    @Test func loadThrowsWhenFileHoldsAnotherYear() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "first", score: 80), year: 2025)
        try FileManager.default.copyItem(at: directory.appending(path: "2025.json"), to: directory.appending(path: "2026.json"))

        await #expect(throws: YearEvaluationsStore.YearMismatchError(requestedYear: 2026, storedYear: 2025)) {
            try await store.load(year: 2026)
        }
    }

    @Test func loadReturnsEmptyAfterDelete() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "first", score: 80), year: 2026)
        try await store.delete(year: 2026)

        #expect(try await store.load(year: 2026) == YearEvaluations(year: 2026, evaluations: []))
    }

    @Test func deleteSucceedsWhenNoFile() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.delete(year: 2026)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try await store.delete(year: 2026)
    }

    @Test func deleteLeavesOtherYears() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "last-year", score: 80), year: 2025)
        try await store.add(evaluation(identifier: "this-year", score: 70), year: 2026)
        try await store.delete(year: 2026)

        #expect(try await store.load(year: 2025).evaluations == [evaluation(identifier: "last-year", score: 80)])
    }

    @Test func evaluationsOfDifferentYearsDoNotMix() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "last-year", score: 80), year: 2025)
        try await store.add(evaluation(identifier: "this-year", score: 70), year: 2026)
        try await store.add(evaluation(identifier: "last-year", score: 20), year: 2026)

        #expect(try await store.load(year: 2025) == YearEvaluations(year: 2025, evaluations: [evaluation(identifier: "last-year", score: 80)]))
        #expect(
            try await store.load(year: 2026)
                == YearEvaluations(
                    year: 2026,
                    evaluations: [
                        evaluation(identifier: "this-year", score: 70),
                        evaluation(identifier: "last-year", score: 20),
                    ]
                )
        )
    }

    @Test func directoryStaysExcludedFromBackupAfterRepeatedSaves() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation(identifier: "first", score: 80), year: 2026)
        try await store.add(evaluation(identifier: "second", score: 40), year: 2026)

        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func concurrentAddsKeepEveryEvaluation() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for photoEvaluation in (0..<20).map({ evaluation(identifier: "photo-\($0)", score: $0) }) {
                group.addTask {
                    try await store.add(photoEvaluation, year: 2026)
                }
            }
            try await group.waitForAll()
        }

        #expect(Set(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier)) == Set((0..<20).map { "photo-\($0)" }))
    }
}
