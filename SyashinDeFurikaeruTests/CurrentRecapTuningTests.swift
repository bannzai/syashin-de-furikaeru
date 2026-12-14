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
        monthlyHighlightCount: 2,
        candidateCount: 7,
        candidateLimitPerMonth: 2,
        prefersFavorites: false,
        excludesScreenshots: false,
        burstMergeIntervalSeconds: 5,
        contentScanPhotoLimit: 12,
        contentScanLongEdgePixels: 128,
        similarPhotoDistance: 0.05,
        excludesUtilityPhotos: false,
        concurrentScanCount: 1,
        imageLongEdgePixels: 256,
        concurrentRequestCount: 4,
        requestTimeoutSeconds: 9,
        commentInstructions: "変えた指示文",
        yearCommentInstructions: "変えたひとことの指示文",
        pageDurationSeconds: 2,
        pageTransitionSeconds: 0.1,
        countUpSeconds: 0.5,
        monthlyPhotoCountStyle: .bars,
        musicVolume: 0.3,
        waitingFlipSeconds: 2,
        waitingMessageSeconds: 5,
        placesPerMonth: 3,
        coordinateDecimalDigits: 1,
        samePlaceDistanceKilometers: 5,
        placesMapMaximumSpanDegrees: 10,
        placesMapMinimumSpanDegrees: 3,
        peopleCount: 4,
        minimumPersonPhotoCount: 2,
        facePhotoLimit: 50,
        minimumFaceSidePixels: 32,
        sameFaceSimilarity: 0.5,
        exportPixelWidth: 540,
        exportPixelHeight: 960,
        videoFramesPerSecond: 10,
        videoMusicFadeOutSeconds: 0.5,
        videoAppendRetryMilliseconds: 5,
        videoStallLimitSeconds: 30
    )

    @Test func changedTuningDiffersFromStandardInEveryValue() {
        #expect(changedTuning.highlightCount != RecapTuning.standard.highlightCount)
        #expect(changedTuning.monthlyHighlightCount != RecapTuning.standard.monthlyHighlightCount)
        #expect(changedTuning.candidateCount != RecapTuning.standard.candidateCount)
        #expect(changedTuning.candidateLimitPerMonth != RecapTuning.standard.candidateLimitPerMonth)
        #expect(changedTuning.prefersFavorites != RecapTuning.standard.prefersFavorites)
        #expect(changedTuning.excludesScreenshots != RecapTuning.standard.excludesScreenshots)
        #expect(changedTuning.burstMergeIntervalSeconds != RecapTuning.standard.burstMergeIntervalSeconds)
        #expect(changedTuning.contentScanPhotoLimit != RecapTuning.standard.contentScanPhotoLimit)
        #expect(changedTuning.contentScanLongEdgePixels != RecapTuning.standard.contentScanLongEdgePixels)
        #expect(changedTuning.similarPhotoDistance != RecapTuning.standard.similarPhotoDistance)
        #expect(changedTuning.excludesUtilityPhotos != RecapTuning.standard.excludesUtilityPhotos)
        #expect(changedTuning.concurrentScanCount != RecapTuning.standard.concurrentScanCount)
        #expect(changedTuning.imageLongEdgePixels != RecapTuning.standard.imageLongEdgePixels)
        #expect(changedTuning.concurrentRequestCount != RecapTuning.standard.concurrentRequestCount)
        #expect(changedTuning.requestTimeoutSeconds != RecapTuning.standard.requestTimeoutSeconds)
        #expect(changedTuning.commentInstructions != RecapTuning.standard.commentInstructions)
        #expect(changedTuning.yearCommentInstructions != RecapTuning.standard.yearCommentInstructions)
        #expect(changedTuning.pageDurationSeconds != RecapTuning.standard.pageDurationSeconds)
        #expect(changedTuning.pageTransitionSeconds != RecapTuning.standard.pageTransitionSeconds)
        #expect(changedTuning.countUpSeconds != RecapTuning.standard.countUpSeconds)
        #expect(changedTuning.monthlyPhotoCountStyle != RecapTuning.standard.monthlyPhotoCountStyle)
        #expect(changedTuning.musicVolume != RecapTuning.standard.musicVolume)
        #expect(changedTuning.waitingFlipSeconds != RecapTuning.standard.waitingFlipSeconds)
        #expect(changedTuning.waitingMessageSeconds != RecapTuning.standard.waitingMessageSeconds)
        #expect(changedTuning.placesPerMonth != RecapTuning.standard.placesPerMonth)
        #expect(changedTuning.coordinateDecimalDigits != RecapTuning.standard.coordinateDecimalDigits)
        #expect(changedTuning.samePlaceDistanceKilometers != RecapTuning.standard.samePlaceDistanceKilometers)
        #expect(changedTuning.placesMapMaximumSpanDegrees != RecapTuning.standard.placesMapMaximumSpanDegrees)
        #expect(changedTuning.placesMapMinimumSpanDegrees != RecapTuning.standard.placesMapMinimumSpanDegrees)
        #expect(changedTuning.peopleCount != RecapTuning.standard.peopleCount)
        #expect(changedTuning.minimumPersonPhotoCount != RecapTuning.standard.minimumPersonPhotoCount)
        #expect(changedTuning.facePhotoLimit != RecapTuning.standard.facePhotoLimit)
        #expect(changedTuning.minimumFaceSidePixels != RecapTuning.standard.minimumFaceSidePixels)
        #expect(changedTuning.sameFaceSimilarity != RecapTuning.standard.sameFaceSimilarity)
        #expect(changedTuning.exportPixelWidth != RecapTuning.standard.exportPixelWidth)
        #expect(changedTuning.exportPixelHeight != RecapTuning.standard.exportPixelHeight)
        #expect(changedTuning.videoFramesPerSecond != RecapTuning.standard.videoFramesPerSecond)
        #expect(changedTuning.videoMusicFadeOutSeconds != RecapTuning.standard.videoMusicFadeOutSeconds)
        #expect(changedTuning.videoAppendRetryMilliseconds != RecapTuning.standard.videoAppendRetryMilliseconds)
        #expect(changedTuning.videoStallLimitSeconds != RecapTuning.standard.videoStallLimitSeconds)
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

    /// 小数の入力欄 (秒数) も、下限より小さい値は下限にする
    @Test func decimalTuningInputValueRaisesValuesBelowMinimum() {
        #expect(tuningInputValue(value: 0.25, minimum: minimumRecapPageDurationSeconds) == minimumRecapPageDurationSeconds)
        #expect(tuningInputValue(value: 0.5, minimum: 0.5 as Double) == 0.5)
        #expect(tuningInputValue(value: 1.5, minimum: 0.5 as Double) == 1.5)
        #expect(tuningInputValue(value: -0.5, minimum: 0.0 as Double) == 0)
    }
}
