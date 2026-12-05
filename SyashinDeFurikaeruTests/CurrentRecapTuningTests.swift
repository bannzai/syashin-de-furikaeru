import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 調整する値の保存・読み出し・既定に戻す処理と、アプリが使う調整する値を決める処理 (currentRecapTuning(userDefaults:hasDeveloperMenu:)) のテスト
struct CurrentRecapTuningTests {
    /// テストごとに別の保存先 (ほかのテストとアプリの保存を混ぜないため)
    private let userDefaults = UserDefaults(suiteName: "CurrentRecapTuningTests-\(UUID().uuidString)")!

    /// 全部の値を RecapTuning.standard から変えた調整する値
    private let changedTuning = RecapTuning(
        highlightCount: 3,
        candidateCount: 7,
        candidateLimitPerMonth: 2,
        prefersFavorites: false,
        excludesScreenshots: false,
        burstMergeIntervalSeconds: 5,
        imageLongEdgePixels: 256,
        concurrentRequestCount: 4,
        requestTimeoutSeconds: 9,
        commentInstructions: "変えた指示文"
    )

    @Test func changedTuningDiffersFromStandardInEveryValue() {
        #expect(changedTuning.highlightCount != RecapTuning.standard.highlightCount)
        #expect(changedTuning.candidateCount != RecapTuning.standard.candidateCount)
        #expect(changedTuning.candidateLimitPerMonth != RecapTuning.standard.candidateLimitPerMonth)
        #expect(changedTuning.prefersFavorites != RecapTuning.standard.prefersFavorites)
        #expect(changedTuning.excludesScreenshots != RecapTuning.standard.excludesScreenshots)
        #expect(changedTuning.burstMergeIntervalSeconds != RecapTuning.standard.burstMergeIntervalSeconds)
        #expect(changedTuning.imageLongEdgePixels != RecapTuning.standard.imageLongEdgePixels)
        #expect(changedTuning.concurrentRequestCount != RecapTuning.standard.concurrentRequestCount)
        #expect(changedTuning.requestTimeoutSeconds != RecapTuning.standard.requestTimeoutSeconds)
        #expect(changedTuning.commentInstructions != RecapTuning.standard.commentInstructions)
    }

    @Test func returnsStandardWhenNothingIsSaved() {
        #expect(savedRecapTuning(userDefaults: userDefaults) == nil)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
    }

    @Test func returnsSavedTuningWithDeveloperMenu() throws {
        try save(recapTuning: changedTuning, userDefaults: userDefaults)
        #expect(savedRecapTuning(userDefaults: userDefaults) == changedTuning)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == changedTuning)
    }

    @Test func returnsStandardWithoutDeveloperMenuEvenWhenSaved() throws {
        try save(recapTuning: changedTuning, userDefaults: userDefaults)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: false) == .standard)
    }

    @Test func overwritesPreviouslySavedTuning() throws {
        try save(recapTuning: .standard, userDefaults: userDefaults)
        try save(recapTuning: changedTuning, userDefaults: userDefaults)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == changedTuning)
    }

    @Test func returnsStandardAfterRemovingSavedTuning() throws {
        try save(recapTuning: changedTuning, userDefaults: userDefaults)
        removeSavedRecapTuning(userDefaults: userDefaults)
        #expect(savedRecapTuning(userDefaults: userDefaults) == nil)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
        removeSavedRecapTuning(userDefaults: userDefaults)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
    }

    @Test func returnsStandardForBrokenSavedValue() {
        userDefaults.set(Data("not json".utf8), forKey: savedRecapTuningUserDefaultsKey)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
    }

    @Test func returnsStandardForSavedValueMissingAField() throws {
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(changedTuning)) as? [String: Any])
        object.removeValue(forKey: "commentInstructions")
        userDefaults.set(try JSONSerialization.data(withJSONObject: object), forKey: savedRecapTuningUserDefaultsKey)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
    }

    @Test func storesChangedTuning() throws {
        try store(recapTuning: changedTuning, userDefaults: userDefaults)
        #expect(savedRecapTuning(userDefaults: userDefaults) == changedTuning)
    }

    @Test func storingStandardRemovesSavedTuning() throws {
        try save(recapTuning: changedTuning, userDefaults: userDefaults)
        try store(recapTuning: .standard, userDefaults: userDefaults)
        #expect(userDefaults.data(forKey: savedRecapTuningUserDefaultsKey) == nil)
        #expect(currentRecapTuning(userDefaults: userDefaults, hasDeveloperMenu: true) == .standard)
    }

    @Test func tuningInputValueRaisesValuesBelowMinimum() {
        #expect(tuningInputValue(value: -1, minimum: 1) == 1)
        #expect(tuningInputValue(value: 0, minimum: 1) == 1)
        #expect(tuningInputValue(value: 1, minimum: 1) == 1)
        #expect(tuningInputValue(value: 2, minimum: 1) == 2)
        #expect(tuningInputValue(value: -1, minimum: 0) == 0)
        #expect(tuningInputValue(value: 0, minimum: 0) == 0)
    }
}
