import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 使えない時の表示の文 (recapUnavailableTexts・photoAccessDeniedTexts) のテスト。
/// issue #31 の「やること」3 が理由ごとに求める、理由の文と次にすることの文の組を、英語の原文で確かめる (テストは英語の環境で動く)
struct RecapUnavailableTextsTests {
    /// 対応していない端末: この端末では使えないことと、対応した iPhone なら見られること
    @Test func deviceNotEligibleSaysThisIPhoneCannotAndWhereToSeeHighlights() {
        let texts = recapUnavailableTexts(reason: .deviceNotEligible)

        #expect(texts.reason == "This iPhone can't use 'Private Cloud Compute'")
        #expect(texts.nextStep == "See AI highlights on an iPhone that supports 'Apple Intelligence'")
    }

    /// 上限に達した・解除の時刻が取れた: 次にすることにその時刻を出す
    @Test func quotaLimitWithResetDateTellsWhenToTryAgain() {
        // 2026-12-24 21:30 UTC。テストの環境の時間帯で書いた時刻が文に入ることを確かめる
        let resetDate = Date(timeIntervalSince1970: 1_798_147_800)
        let texts = recapUnavailableTexts(reason: .quotaLimitReached(resetDate: resetDate))

        #expect(texts.reason == "You've reached the limit for 'Private Cloud Compute'")
        #expect(texts.nextStep == "Try again after \(resetDate.formatted(date: .abbreviated, time: .shortened))")
    }

    /// 上限に達した・解除の時刻が取れない: 時間をおいて試すことを出す
    @Test func quotaLimitWithoutResetDateTellsToWait() {
        let texts = recapUnavailableTexts(reason: .quotaLimitReached(resetDate: nil))

        #expect(texts.reason == "You've reached the limit for 'Private Cloud Compute'")
        #expect(texts.nextStep == "Wait a while and try again")
    }

    /// 通信できない: 通信を確かめてやり直すことを出す
    @Test func networkFailureTellsToCheckConnection() {
        let texts = recapUnavailableTexts(reason: .networkFailure)

        #expect(texts.reason == "Couldn't connect to 'Private Cloud Compute'")
        #expect(texts.nextStep == "Check your connection and try again")
    }

    /// 準備ができていない・受け付けられなかった (issue の 4 つの理由の外にある、PCC を使えない理由) にも、次にすることの文がある
    @Test func otherReasonsAlsoHaveNextStep() {
        let systemNotReady = recapUnavailableTexts(reason: .systemNotReady)
        let serviceUnavailable = recapUnavailableTexts(reason: .serviceUnavailable)

        #expect(systemNotReady.reason == "'Private Cloud Compute' isn't ready")
        #expect(systemNotReady.nextStep == "Turn on 'Apple Intelligence' in Settings and try again")
        #expect(serviceUnavailable.reason == "'Private Cloud Compute' isn't available right now")
        #expect(serviceUnavailable.nextStep == "Wait a while and try again")
    }

    /// 写真の許可が無い: 許可が無いことと、設定アプリで許可することを出す (設定アプリを開くボタンはアラートが出す)
    @Test func photoAccessDeniedTellsToAllowInSettings() {
        let texts = photoAccessDeniedTexts()

        #expect(texts.reason == "Photo access is off")
        #expect(texts.nextStep == "Allow photo access in Settings to make your recap")
    }
}
