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
            evaluatedAt: Date(timeIntervalSince1970: 1_767_225_600 + secondsAfterStart),
            // 2026-01-01 00:00 UTC の 1 日前 (撮った日時は評価の時刻より前)
            capturedAt: Date(timeIntervalSince1970: 1_767_225_600 - 86_400)
        )
    }

    /// 足した評価が、足した順のまま秒未満の時刻も同じ値で読み出せる
    @Test func loadReturnsWhatWasAdded() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        try await store.add(evaluation: evaluation(identifier: "second", score: 40, secondsAfterStart: 5.5), year: 2026)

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

    /// 別の置き場のインスタンス (アプリを開き直した時) からも、保存した評価を読み出せる
    @Test func loadReadsFileWrittenByAnotherStoreInstance() async throws {
        try await YearEvaluationsStore(directory: directory).add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)

        #expect(try await YearEvaluationsStore(directory: directory).load(year: 2026).evaluations == [evaluation(identifier: "first", score: 80)])
    }

    /// 同じ写真の評価を足すと行は増えず、元の位置で新しい評価に置き換わる
    @Test func addingSamePhotoTwiceKeepsOneRowWithNewerEvaluationInPlace() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "same", score: 10, awardTitle: "古い賞"), year: 2026)
        try await store.add(evaluation: evaluation(identifier: "other", score: 50), year: 2026)
        try await store.add(evaluation: evaluation(identifier: "same", score: 90, awardTitle: "新しい賞", secondsAfterStart: 60), year: 2026)

        #expect(
            try await store.load(year: 2026).evaluations == [
                evaluation(identifier: "same", score: 90, awardTitle: "新しい賞", secondsAfterStart: 60),
                evaluation(identifier: "other", score: 50),
            ]
        )
    }

    /// ファイルが無い年の読み出しは、評価が 0 件の一覧を返す
    @Test func loadReturnsEmptyWhenNoFileForYear() async throws {
        #expect(try await YearEvaluationsStore(directory: directory).load(year: 2026) == YearEvaluations(year: 2026, evaluations: []))
    }

    /// JSON として読めないファイルの読み出しは、0 件にせずエラーを投げる
    @Test func loadThrowsForBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).load(year: 2026)
        }
    }

    /// 読めないファイルがある年に評価を足すとエラーを投げ、ファイルの中身を書き換えない
    @Test func addDoesNotOverwriteBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        }
        #expect(try Data(contentsOf: directory.appending(path: "2026.json")) == Data("{ not json".utf8))
    }

    /// 読めないファイルがある年に断られた写真を足すとエラーを投げ、ファイルの中身を書き換えない
    @Test func addingRefusedPhotoDoesNotOverwriteBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).add(refusedAssetLocalIdentifier: "refused", year: 2026)
        }
        #expect(try Data(contentsOf: directory.appending(path: "2026.json")) == Data("{ not json".utf8))
    }

    /// ファイルの中の年が読み出しを頼んだ年と違う時は、別の年の評価を返さずエラーを投げる
    @Test func loadThrowsWhenFileHoldsAnotherYear() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2025)
        try FileManager.default.copyItem(at: directory.appending(path: "2025.json"), to: directory.appending(path: "2026.json"))

        await #expect(throws: YearEvaluationsStore.YearMismatchError(requestedYear: 2026, storedYear: 2025)) {
            try await store.load(year: 2026)
        }
    }

    /// 削除した年の読み出しは、評価が 0 件の一覧を返す
    @Test func loadReturnsEmptyAfterDelete() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        try await store.delete(year: 2026)

        #expect(try await store.load(year: 2026) == YearEvaluations(year: 2026, evaluations: []))
    }

    /// 設定の「保存した評価を削除」(store.delete) の後は、その年の評価・入れ替えた 12 選・1 年のひとことがどれも読み出せず (評価 0 件)、ほかの年の評価は残る
    @Test func deleteRemovesSwappedHighlightsAndYearCommentButKeepsOtherYears() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        try await store.save(selectedHighlightAssetLocalIdentifiers: ["first"], year: 2026)
        try await store.save(yearComment: YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: .distantPast), year: 2026)
        try await store.add(evaluation: evaluation(identifier: "last-year", score: 60), year: 2025)
        // 消す前に 3 つとも保存されていることを確かめ、消した後の 0 件が消したことによると分かるようにする
        let saved = try await store.load(year: 2026)
        #expect(saved.evaluations.count == 1 && saved.selectedHighlightAssetLocalIdentifiers == ["first"] && saved.yearComment?.text == "ひとこと")

        try await store.delete(year: 2026)

        #expect(try await store.load(year: 2026) == YearEvaluations(year: 2026, evaluations: [], selectedHighlightAssetLocalIdentifiers: nil, yearComment: nil))
        #expect(try await store.load(year: 2025).evaluations == [evaluation(identifier: "last-year", score: 60)])
    }

    /// 設定の削除の操作 (deleteSavedEvaluationsReturningError) は、消せた時に理由を返さず (nil)、その年の評価が 0 件になる
    @Test func settingsDeletionReturnsNoErrorAndRemovesEvaluations() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)

        #expect(await deleteSavedEvaluationsReturningError(store: store, year: 2026) == nil)
        #expect(try await store.load(year: 2026).evaluations.isEmpty)
    }

    /// 設定の削除の操作は、ファイルを消せない時 (置き場が書き込めない) に理由の説明を返し、評価は残る (設定に留まりアラートで理由を出す分岐)
    @Test func settingsDeletionReturnsErrorWhenFileCannotBeRemoved() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        // 0o555: 読めるが書けない置き場にし、中のファイルを消せなくする。0o755 は終わった後に一時ディレクトリを片付けられるよう戻す値
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path(percentEncoded: false))
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path(percentEncoded: false)) }

        let errorDescription = await deleteSavedEvaluationsReturningError(store: store, year: 2026)

        #expect(errorDescription != nil && errorDescription?.isEmpty == false)
        #expect(try await store.load(year: 2026).evaluations == [evaluation(identifier: "first", score: 80)])
    }

    /// ディレクトリもファイルも無い時と、ディレクトリだけある時の削除が、どちらも成功する
    @Test func deleteSucceedsWhenNoFile() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.delete(year: 2026)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try await store.delete(year: 2026)
    }

    /// ある年を削除しても、ほかの年の評価は残る
    @Test func deleteLeavesOtherYears() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "last-year", score: 80), year: 2025)
        try await store.add(evaluation: evaluation(identifier: "this-year", score: 70), year: 2026)
        try await store.delete(year: 2026)

        #expect(try await store.load(year: 2025).evaluations == [evaluation(identifier: "last-year", score: 80)])
    }

    /// 同じ写真でも年が違えば別の一覧に入り、年どうしで評価が混ざらない
    @Test func evaluationsOfDifferentYearsDoNotMix() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "last-year", score: 80), year: 2025)
        try await store.add(evaluation: evaluation(identifier: "this-year", score: 70), year: 2026)
        try await store.add(evaluation: evaluation(identifier: "last-year", score: 20), year: 2026)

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

    /// 置き場のディレクトリの、バックアップから外す指定 (isExcludedFromBackup) を読む。
    /// URL は読んだ resource value を持ち続けることがあるため、持っている値を捨ててからファイルシステムの値を読む
    private func directoryIsExcludedFromBackup() throws -> Bool? {
        var url = directory
        url.removeAllCachedResourceValues()
        return try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
    }

    /// 置き場のディレクトリの、バックアップから外す指定を excluded にする (保存の間に指定が外れた状態を作るため)
    private func setDirectoryExcludedFromBackup(excluded: Bool) throws {
        try (directory as NSURL).setResourceValue(excluded, forKey: .isExcludedFromBackupKey)
    }

    /// 保存の間にバックアップから外す指定が外れても、次の保存 (評価の追加と、12 選の並びの保存) で置き場のディレクトリに付け直す
    @Test func eachSaveReappliesBackupExclusionToDirectory() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        #expect(try directoryIsExcludedFromBackup() == true)

        try setDirectoryExcludedFromBackup(excluded: false)
        // 指定を外した状態を作れていなければ、付け直しを確かめられない
        try #require(try directoryIsExcludedFromBackup() == false)
        try await store.add(evaluation: evaluation(identifier: "second", score: 40), year: 2026)
        #expect(try directoryIsExcludedFromBackup() == true)

        try setDirectoryExcludedFromBackup(excluded: false)
        try #require(try directoryIsExcludedFromBackup() == false)
        #expect(try await store.save(selectedHighlightAssetLocalIdentifiers: ["second"], year: 2026))
        #expect(try directoryIsExcludedFromBackup() == true)
    }

    /// 評価を同時に足しても、足したすべての評価が残る
    @Test func concurrentAddsKeepEveryEvaluation() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for photoEvaluation in (0..<20).map({ evaluation(identifier: "photo-\($0)", score: $0) }) {
                group.addTask {
                    try await store.add(evaluation: photoEvaluation, year: 2026)
                }
            }
            try await group.waitForAll()
        }

        #expect(Set(try await store.load(year: 2026).evaluations.map(\.assetLocalIdentifier)) == Set((0..<20).map { "photo-\($0)" }))
    }

    /// 12 選の入れ替えの並びを保存すると、別の置き場のインスタンス (アプリを開き直した時) から読み直しても残り、評価は変わらない
    @Test func selectedHighlightsSurviveReload() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)

        #expect(try await store.save(selectedHighlightAssetLocalIdentifiers: ["first", "missing"], year: 2026))

        let reloaded = try await YearEvaluationsStore(directory: directory).load(year: 2026)
        #expect(reloaded.selectedHighlightAssetLocalIdentifiers == ["first", "missing"])
        #expect(reloaded.evaluations == [evaluation(identifier: "first", score: 80)])
    }

    /// 1 年のひとことの保存は、頼んでいる間に保存された入れ替えの並びと、頼んでいる間に足された評価を上書きしない
    @Test func savingYearCommentKeepsSelectionSavedWhileRequesting() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        // ひとことを頼んだ時の 12 選
        let yearComment = YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: Date(timeIntervalSince1970: 1_767_225_700))
        // 頼んでいる間に、評価が足され、利用者が 12 選を入れ替えた
        try await store.add(evaluation: evaluation(identifier: "second", score: 90), year: 2026)
        try await store.save(selectedHighlightAssetLocalIdentifiers: ["second"], year: 2026)

        #expect(try await store.save(yearComment: yearComment, year: 2026))

        let reloaded = try await store.load(year: 2026)
        #expect(reloaded.selectedHighlightAssetLocalIdentifiers == ["second"])
        #expect(reloaded.evaluations.map(\.assetLocalIdentifier) == ["first", "second"])
        #expect(reloaded.yearComment == yearComment)
    }

    /// ファイルが無い年には、入れ替えの並びもひとことも保存せず (false を返し)、ファイルを作らない
    @Test func savingSelectionOrCommentWithoutFileDoesNotCreateFile() async throws {
        let store = YearEvaluationsStore(directory: directory)

        #expect(try await !store.save(selectedHighlightAssetLocalIdentifiers: ["first"], year: 2026))
        #expect(
            try await !store.save(yearComment: YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: .now), year: 2026)
        )
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "2026.json").path(percentEncoded: false)))
    }

    /// 読めないファイルがある年には、入れ替えの並びを保存せずにエラーを投げ、ファイルの中身を書き換えない
    @Test func savingSelectionDoesNotOverwriteBrokenFile() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).save(selectedHighlightAssetLocalIdentifiers: ["first"], year: 2026)
        }
        #expect(try Data(contentsOf: directory.appending(path: "2026.json")) == Data("{ not json".utf8))
    }

    /// 断られた写真を足すと、断られた順に 1 回ずつ残り、保存してある評価・入れ替えた 12 選・1 年のひとことは変わらない。同じ写真をもう一度足しても増えない
    @Test func addingRefusedPhotoKeepsOtherValuesAndDoesNotDuplicate() async throws {
        let store = YearEvaluationsStore(directory: directory)
        let yearComment = YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: Date(timeIntervalSince1970: 1_767_225_700))
        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        try await store.save(selectedHighlightAssetLocalIdentifiers: ["first"], year: 2026)
        try await store.save(yearComment: yearComment, year: 2026)

        try await store.add(refusedAssetLocalIdentifier: "refused-1", year: 2026)
        try await store.add(refusedAssetLocalIdentifier: "refused-2", year: 2026)
        try await store.add(refusedAssetLocalIdentifier: "refused-1", year: 2026)

        #expect(
            try await YearEvaluationsStore(directory: directory).load(year: 2026)
                == YearEvaluations(
                    year: 2026,
                    evaluations: [evaluation(identifier: "first", score: 80)],
                    refusedAssetLocalIdentifiers: ["refused-1", "refused-2"],
                    selectedHighlightAssetLocalIdentifiers: ["first"],
                    yearComment: yearComment
                )
        )
    }

    /// 評価がまだ無い年に断られた写真を足すと、評価が 0 件のまま断られた記録が残り、その後に足した評価とひとことの保存でも消えない
    @Test func refusedPhotoIsSavedWithoutEvaluationsAndSurvivesLaterSaves() async throws {
        let store = YearEvaluationsStore(directory: directory)
        #expect(
            try await store.add(refusedAssetLocalIdentifier: "refused", year: 2026)
                == YearEvaluations(year: 2026, evaluations: [], refusedAssetLocalIdentifiers: ["refused"])
        )

        try await store.add(evaluation: evaluation(identifier: "first", score: 80), year: 2026)
        try await store.save(yearComment: YearComment(text: "ひとこと", highlightAssetLocalIdentifiers: ["first"], requestedAt: .distantPast), year: 2026)
        #expect(try await store.load(year: 2026).refusedAssetLocalIdentifiers == ["refused"])
    }

    /// 設定の「保存した評価を削除」の後は、断られた記録も読み出せない
    @Test func settingsDeletionRemovesRefusedPhotos() async throws {
        let store = YearEvaluationsStore(directory: directory)
        try await store.add(refusedAssetLocalIdentifier: "refused", year: 2026)

        #expect(await deleteSavedEvaluationsReturningError(store: store, year: 2026) == nil)
        #expect(try await store.load(year: 2026).refusedAssetLocalIdentifiers == nil)
    }

    /// 断られた写真を足す前の版が保存したファイル (そのキーが無い) から、評価と入れ替えた 12 選と 1 年のひとことを失わずに読み出せる
    @Test func loadReadsFileSavedBeforeRefusedPhotos() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(
            #"{"year":2026,"evaluations":[{"assetLocalIdentifier":"first","score":80,"awardTitle":"賞","comment":"講評","evaluatedAt":0,"capturedAt":0}],"selectedHighlightAssetLocalIdentifiers":["first"],"yearComment":{"text":"ひとこと","highlightAssetLocalIdentifiers":["first"],"requestedAt":0}}"#
                .utf8
        ).write(to: directory.appending(path: "2026.json"))

        let loaded = try await YearEvaluationsStore(directory: directory).load(year: 2026)
        #expect(loaded.evaluations.map(\.assetLocalIdentifier) == ["first"])
        #expect(loaded.selectedHighlightAssetLocalIdentifiers == ["first"])
        #expect(loaded.yearComment?.text == "ひとこと")
        #expect(loaded.refusedAssetLocalIdentifiers == nil)
    }

    /// 撮った日時を足す前の形 (capturedAt の無い評価) で保存したファイルは、読み出すとエラーを投げる (呼び出し側が消して作り直す)
    @Test func loadThrowsForFileSavedBeforeCapturedAt() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(
            #"{"year":2026,"evaluations":[{"assetLocalIdentifier":"first","score":80,"awardTitle":"賞","comment":"講評","evaluatedAt":0}]}"#.utf8
        ).write(to: directory.appending(path: "2026.json"))

        await #expect(throws: DecodingError.self) {
            try await YearEvaluationsStore(directory: directory).load(year: 2026)
        }
    }
}
