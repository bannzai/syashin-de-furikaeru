import CoreGraphics
import Testing

@testable import SyashinDeFurikaeru

/// まとめのページ (ページ 6)
private let summaryPage = YearSummaryPage(year: 2026, photoCount: 1_234, busiestMonth: 8, highlights: [], photoImages: [:], yearComment: nil)
/// 共有のページ (ページ 7)。「画像を共有」と「動画を共有」のボタンを出す
private let sharePage = ShareSummaryPage(year: 2026, photoCount: 1_234, monthlyCounts: Array(repeating: 0, count: 12), placeCount: 0, highlights: [], photoImages: [:])
/// 12 選のページ (ページ 5)。「写真を入れ替える」のボタンを出す
private let yearHighlightsPage = YearHighlightsPage(year: 2026, highlights: [], monthlyEvaluations: [], calendar: tokyoCalendar, photoImages: [:])

/// 切り替わりの秒数が 1 秒の調整する値
private let oneSecondTransitionTuning = {
    var tuning = RecapTuning.standard
    tuning.pageTransitionSeconds = 1
    return tuning
}()

/// pages の pageIndex のページへ、fromPageIndex のページから elapsedSeconds 秒たった時のボタンの濃さ
private func actionOpacity(pages: [any RecapPage], pageIndex: Int, fromPageIndex: Int?, elapsedSeconds: Double) -> Double {
    recapPageActionOpacity(
        pages: pages,
        position: RecapPlaybackPosition(pageIndex: pageIndex, fromPageIndex: fromPageIndex, elapsedSeconds: elapsedSeconds),
        tuning: oneSecondTransitionTuning
    )
}

/// ページの下に重ねるボタンの濃さ (recapPageActionOpacity) のテスト
struct RecapPageActionOpacityTests {
    /// まとめのページから共有のページへ進んだ直後は、ボタンを出さない (前のページの絵の上にボタンだけが先に出ない)
    @Test func shareButtonIsHiddenAtStartOfTransition() {
        #expect(actionOpacity(pages: [summaryPage, sharePage], pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0) == 0)
    }

    /// 切り替わりの途中は、ページだけの要素と同じ濃さで現れてくる
    @Test func shareButtonFadesInWithPageContent() {
        let pages: [any RecapPage] = [summaryPage, sharePage]
        let position = RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0.5)
        let opacity = recapPageActionOpacity(pages: pages, position: position, tuning: oneSecondTransitionTuning)
        #expect(opacity == 0.5)
        #expect(opacity == recapFrameAppearance(pages: pages, position: position, tuning: oneSecondTransitionTuning).contentOpacity)
        // 始めはゆっくり現れる (切り替わりの進み具合と同じ)
        #expect(actionOpacity(pages: pages, pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0.25) > 0)
        #expect(actionOpacity(pages: pages, pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0.25) < 0.25)
    }

    /// 切り替わりの秒数がたった後は、不透明で出す
    @Test func shareButtonIsOpaqueAfterTransition() {
        #expect(actionOpacity(pages: [summaryPage, sharePage], pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 1) == 1)
        #expect(actionOpacity(pages: [summaryPage, sharePage], pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 5) == 1)
    }

    /// 12 選のページの「写真を入れ替える」も、前のページから進んだ直後は出さず、切り替わりが終わると不透明で出す
    @Test func swapButtonFollowsTransition() {
        let pages: [any RecapPage] = [summaryPage, yearHighlightsPage]
        #expect(actionOpacity(pages: pages, pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 0) == 0)
        #expect(actionOpacity(pages: pages, pageIndex: 1, fromPageIndex: 0, elapsedSeconds: 1) == 1)
    }

    /// 前のページが無い時 (振り返りを開いて最初のページ) は、切り替わりが無いため始めから不透明で出す
    @Test func buttonIsOpaqueWithoutPreviousPage() {
        #expect(actionOpacity(pages: [sharePage], pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 0) == 1)
    }
}
