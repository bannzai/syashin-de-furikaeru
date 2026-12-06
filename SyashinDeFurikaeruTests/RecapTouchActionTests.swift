import Testing

@testable import SyashinDeFurikaeru

/// 振り返りの画面から指を離した時の操作 (recapTouchAction) のテスト
struct RecapTouchActionTests {
    /// 短く触って離すと、右半分 (真ん中を含む) なら次へ、左半分なら前へ進む
    @Test func shortTouchShowsNextOnRightHalfAndPreviousOnLeftHalf() {
        #expect(recapTouchAction(touchX: 300, width: 400, pressedSeconds: 0.1) == .showNextPage)
        #expect(recapTouchAction(touchX: 200, width: 400, pressedSeconds: 0.1) == .showNextPage)
        #expect(recapTouchAction(touchX: 199, width: 400, pressedSeconds: 0.1) == .showPreviousPage)
    }

    /// recapTapMaximumSeconds 秒以上置いた指は長押しとみなし、ページを変えない
    @Test func longTouchKeepsPage() {
        #expect(recapTouchAction(touchX: 300, width: 400, pressedSeconds: recapTapMaximumSeconds - 0.01) == .showNextPage)
        #expect(recapTouchAction(touchX: 300, width: 400, pressedSeconds: recapTapMaximumSeconds) == .none)
        #expect(recapTouchAction(touchX: 100, width: 400, pressedSeconds: 2) == .none)
    }
}
