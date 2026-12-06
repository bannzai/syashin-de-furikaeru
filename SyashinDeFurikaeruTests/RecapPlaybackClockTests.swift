import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 見せ始めた時刻
private let startDate = Date(timeIntervalSinceReferenceDate: 1_000_000)

/// startDate から seconds 秒たった時刻
private func date(seconds: Double) -> Date {
    startDate.addingTimeInterval(seconds)
}

/// 振り返りのページの進み方 (RecapPlaybackClock) のテスト。時刻は外から渡す
struct RecapPlaybackClockTests {
    /// 3 ページの振り返りを startDate から見せる時計
    private let clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)

    @Test func startsAtFirstPageWithoutPreviousPage() {
        #expect(clock.position(now: startDate, pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 0))
        #expect(clock.position(now: date(seconds: 5.5), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 5.5))
    }

    @Test func advancesToNextPageWhenPageDurationPasses() {
        #expect(clock.position(now: date(seconds: 6), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0))
        #expect(clock.position(now: date(seconds: 13), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 2, fromPageIndex: 1, elapsedSeconds: 1))
    }

    @Test func staysAtLastPageAndKeepsCountingSeconds() {
        #expect(clock.position(now: date(seconds: 100), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 2, fromPageIndex: 1, elapsedSeconds: 88))
    }

    /// 1 ページを見せる秒数 (調整する値) を変えると、同じ時刻でも見せるページが変わる
    @Test func pageDurationChangesWhenPagesAdvance() {
        #expect(clock.position(now: date(seconds: 3), pageDurationSeconds: 6).pageIndex == 0)
        #expect(clock.position(now: date(seconds: 3), pageDurationSeconds: 2) == RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 1))
    }

    /// 0 秒以下を渡しても割り算で壊れず、下限の秒数で進む
    @Test func pageDurationBelowMinimumUsesMinimum() {
        #expect(clock.position(now: date(seconds: 0.25), pageDurationSeconds: 0).pageIndex == 0)
        #expect(clock.position(now: date(seconds: minimumRecapPageDurationSeconds), pageDurationSeconds: -1).pageIndex == 1)
    }

    @Test func nextPageStartsNextPageFromCurrentPage() {
        var clock = clock
        clock.showNextPage(now: date(seconds: 2), pageDurationSeconds: 6)
        #expect(clock.position(now: date(seconds: 2), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0))
        #expect(clock.position(now: date(seconds: 9), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 2, fromPageIndex: 1, elapsedSeconds: 1))
    }

    @Test func nextPageOnLastPageDoesNothing() {
        var clock = clock
        clock.showNextPage(now: date(seconds: 20), pageDurationSeconds: 6)
        #expect(clock.position(now: date(seconds: 20), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 2, fromPageIndex: 1, elapsedSeconds: 8))
    }

    @Test func previousPageGoesBackWithCurrentPageAsPreviousPage() {
        var clock = clock
        clock.showPreviousPage(now: date(seconds: 8), pageDurationSeconds: 6)
        #expect(clock.position(now: date(seconds: 9), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: 1, elapsedSeconds: 1))
    }

    @Test func previousPageOnFirstPageRestartsFirstPage() {
        var clock = clock
        clock.showPreviousPage(now: date(seconds: 4), pageDurationSeconds: 6)
        #expect(clock.position(now: date(seconds: 5), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 1))
    }

    @Test func pauseStopsSecondsAndResumeContinuesFromPausedPosition() {
        var clock = clock
        clock.pause(now: date(seconds: 4))
        #expect(clock.isPaused)
        #expect(clock.position(now: date(seconds: 30), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 4))
        clock.resume(now: date(seconds: 30))
        #expect(!clock.isPaused)
        #expect(clock.position(now: date(seconds: 31), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 5))
        #expect(clock.position(now: date(seconds: 32), pageDurationSeconds: 6) == RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0))
    }

    /// 止めている間にもう一度止めても、最初に止めた時刻のまま
    @Test func pauseTwiceKeepsFirstPausedDate() {
        var clock = clock
        clock.pause(now: date(seconds: 1))
        clock.pause(now: date(seconds: 3))
        clock.resume(now: date(seconds: 10))
        #expect(clock.position(now: date(seconds: 10), pageDurationSeconds: 6).elapsedSeconds == 1)
    }

    @Test func resumeWithoutPauseDoesNothing() {
        var clock = clock
        clock.resume(now: date(seconds: 10))
        #expect(clock == self.clock)
    }

    /// 進み具合の線の区切りの埋まり具合: 前のページは 1、後のページは 0、今のページは見せた秒数の割合
    @Test func pageProgressFillsPreviousPagesAndCurrentPageBySeconds() {
        let position = RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 3)
        #expect(recapPageProgress(pageIndex: 0, position: position, pageDurationSeconds: 6) == 1)
        #expect(recapPageProgress(pageIndex: 1, position: position, pageDurationSeconds: 6) == 0.5)
        #expect(recapPageProgress(pageIndex: 2, position: position, pageDurationSeconds: 6) == 0)
        #expect(recapPageProgress(pageIndex: 1, position: RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 60), pageDurationSeconds: 6) == 1)
    }
}
