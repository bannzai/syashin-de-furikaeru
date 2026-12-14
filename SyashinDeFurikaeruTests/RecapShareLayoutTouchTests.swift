import SwiftUI
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// view か、view を載せている親のどれかが横送りの一覧 (UIScrollView) か。view が nil の時は false
private func isInsideScrollView(view: UIView?) -> Bool {
    guard let view else { return false }
    return view is UIScrollView || isInsideScrollView(view: view.superview)
}

/// 最後のページに重ねる形の一覧 (RecapShareLayoutPicker) が、指の操作をいつから受けるかのテスト
struct RecapShareLayoutTouchTests {
    /// 最後のページへ切り替わる途中で一覧が半分の濃さになるまでは、一覧の場所の指の操作を一覧に渡さず、半分の濃さを過ぎると一覧に渡す。
    /// 振り返りの画面を本当に出し、一覧の真ん中の指の操作が初めて一覧に届いた時刻を測る。届いてよい時刻は画面を作る前の時刻から数えるため、環境が遅くても、早すぎるとは判定しない
    @Test func layoutListReceivesTouchesOnlyAfterHalfOpacity() async throws {
        var tuning = RecapTuning.standard
        tuning.pageDurationSeconds = minimumRecapPageDurationSeconds
        // 4: 半分の濃さになるまでの 2 秒が、画面の出し入れの遅れ (ふつう 1 秒かからない) より長く、薄い間に届いたことを見分けられる長さ
        tuning.pageTransitionSeconds = 4
        // 0: テストで音を出さない
        tuning.musicVolume = 0
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        let startDate = Date.now
        window.rootViewController = UIHostingController(
            rootView: RecapPlayerView(
                pages: [
                    PhotoCountPage(year: 2026, photoCount: 3_482),
                    ShareSummaryPage(year: 2026, photoCount: 3_482, monthlyCounts: Array(repeating: 0, count: 12), placeCount: 0, highlights: [], photoImages: [:]),
                ],
                year: 2026,
                tuning: tuning,
                onClose: {},
                onSelectYearHighlights: { _ in },
                loadSwapChoiceImage: { _ in nil }
            )
            .environment(\.scenePhase, .active)
        )
        window.makeKeyAndVisible()
        defer {
            window.rootViewController = nil
            window.isHidden = true
        }
        let layoutListCenter = CGPoint(x: ShareSummaryPage.previewFrame.midX * window.bounds.width, y: ShareSummaryPage.previewFrame.midY * window.bounds.height)
        // 15: 最初のページの 0.5 秒と切り替わりの 4 秒に、CI の simulator の遅れを足した上限の見当
        while !isInsideScrollView(view: window.hitTest(layoutListCenter, with: nil)), Date.now.timeIntervalSince(startDate) < 15 {
            try await Task.sleep(for: .milliseconds(20))
        }
        // 2.5: 最初のページの 0.5 秒と、4 秒の切り替わりが半分進む 2 秒
        #expect(Date.now.timeIntervalSince(startDate) >= 2.5, "一覧が半分の濃さになる前に指の操作を受けた")
        #expect(isInsideScrollView(view: window.hitTest(layoutListCenter, with: nil)), "一覧が指の操作を受けないまま終わった")
    }
}
