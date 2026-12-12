import CoreGraphics
import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// 背景色と動く要素を決めて渡せるページ。ページだけの要素は描かない
private nonisolated struct StubPage: RecapPage {
    /// 背景色
    let backgroundColor: RecapColor
    /// 文字の色は使わない
    var foregroundColor: RecapColor { .ink }
    /// 名前は使わない
    var pageName: LocalizedStringResource { "Stub" }
    /// 秒数によらず返す動く要素
    let elements: [RecapHeroElement]

    /// elements を返す
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] { elements }

    /// 何も描かない
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView { AnyView(EmptyView()) }
}

/// 黒
private let black = RecapColor(red: 0, green: 0, blue: 0)
/// 白
private let white = RecapColor(red: 1, green: 1, blue: 1)

/// 前のページ: 黒い背景に、id が panel の四角 (左上) と、このページにだけある数字
private let fromPage = StubPage(
    backgroundColor: black,
    elements: [
        RecapHeroElement(id: "panel", kind: .roundedRectangle(cornerRadius: 0), frame: CGRect(x: 0, y: 0, width: 0.25, height: 0.25), color: black),
        RecapHeroElement(id: "onlyFrom", kind: .number(value: 1, finalValue: 1, isCentered: true), frame: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.25), color: white),
    ]
)
/// 次のページ: 白い背景に、id が panel の四角 (右下) と、このページにだけある四角
private let toPage = StubPage(
    backgroundColor: white,
    elements: [
        RecapHeroElement(id: "panel", kind: .roundedRectangle(cornerRadius: 0.5), frame: CGRect(x: 0.5, y: 0.5, width: 0.75, height: 0.75), color: white),
        RecapHeroElement(id: "onlyTo", kind: .roundedRectangle(cornerRadius: 0), frame: CGRect(x: 0, y: 0, width: 1, height: 0.25), color: black),
    ]
)

/// 切り替わりの秒数が 1 秒の調整する値
private let oneSecondTransitionTuning = {
    var tuning = RecapTuning.standard
    tuning.pageTransitionSeconds = 1
    return tuning
}()

/// 前のページから次のページへ elapsedSeconds 秒たった時の絵
private func transitionAppearance(elapsedSeconds: Double, tuning: RecapTuning = oneSecondTransitionTuning) -> RecapFrameAppearance {
    recapFrameAppearance(pages: [fromPage, toPage], position: RecapPlaybackPosition(pageIndex: 1, fromPageIndex: 0, elapsedSeconds: elapsedSeconds), tuning: tuning)
}

/// 経過の秒数だけで絵が決まる処理 (数え上がり・切り替わり・ページ 1 の数字・いちばん多い月) のテスト
struct RecapPageTests {
    @Test func countedUpValueStartsAtZeroAndReachesTargetAfterCountUpSeconds() {
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: 0, countUpSeconds: 1.2) == 0)
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: 1.2, countUpSeconds: 1.2) == 1000)
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: 30, countUpSeconds: 1.2) == 1000)
    }

    @Test func countedUpValueIsBetweenZeroAndTargetInTheMiddle() {
        let value = recapCountedUpValue(target: 1000, elapsedSeconds: 0.6, countUpSeconds: 1.2)
        #expect(value > 0)
        #expect(value < 1000)
        // 数え上がりは増え続け、後の秒数ほど大きい
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: 0.3, countUpSeconds: 1.2) < value)
        #expect(value < recapCountedUpValue(target: 1000, elapsedSeconds: 0.9, countUpSeconds: 1.2))
    }

    /// 負の秒数は 0 秒、0 秒以下の数え上がりの秒数は数え上がりなし、0 枚は 0 のまま
    @Test func countedUpValueHandlesEdgeInputs() {
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: -1, countUpSeconds: 1.2) == 0)
        #expect(recapCountedUpValue(target: 1000, elapsedSeconds: 0, countUpSeconds: 0) == 1000)
        #expect(recapCountedUpValue(target: 0, elapsedSeconds: 0.6, countUpSeconds: 1.2) == 0)
    }

    /// 動きが終わる秒数は、数え上がる秒数と切り替わりの秒数の大きい方。どちらも 0 以下の時は 0
    @Test func motionFinishedSecondsIsLongerOfCountUpAndTransition() {
        var tuning = RecapTuning.standard
        tuning.countUpSeconds = 1.2
        tuning.pageTransitionSeconds = 0.6
        #expect(recapMotionFinishedSeconds(tuning: tuning) == 1.2)
        tuning.pageTransitionSeconds = 2
        #expect(recapMotionFinishedSeconds(tuning: tuning) == 2)
        tuning.countUpSeconds = -1
        tuning.pageTransitionSeconds = 0
        #expect(recapMotionFinishedSeconds(tuning: tuning) == 0)
    }

    /// 既定の 1 ページを見せる秒数は 5.6 秒 (owner の指定で 6 秒から 0.4 秒縮めた。issue #94)。ページの動き (数え上がりと切り替わり) は、次のページへ進む前に終わる
    @Test func standardPageDurationLeavesTimeAfterMotion() {
        #expect(RecapTuning.standard.pageDurationSeconds == 5.6)
        #expect(recapMotionFinishedSeconds(tuning: .standard) < RecapTuning.standard.pageDurationSeconds)
    }

    /// ページ 1 の数字は、渡した秒数だけで決まる (0 秒で 0、数え上がる秒数の後で本当の枚数、途中はその間)
    @Test func photoCountPageNumberIsDecidedByElapsedSeconds() {
        let page = PhotoCountPage(year: 2026, photoCount: 1234)
        let tuning = RecapTuning.standard
        #expect(numberValue(page: page, elapsedSeconds: 0, tuning: tuning) == 0)
        #expect(numberValue(page: page, elapsedSeconds: tuning.countUpSeconds, tuning: tuning) == 1234)
        let middleValue = numberValue(page: page, elapsedSeconds: tuning.countUpSeconds / 2, tuning: tuning)
        #expect(middleValue > 0 && middleValue < 1234)
    }

    /// 数字が数え上がる秒数 (調整する値) を変えると、同じ秒数でも見せる数字が変わる
    @Test func countUpSecondsChangesPhotoCountPageNumber() {
        let page = PhotoCountPage(year: 2026, photoCount: 1234)
        var slowTuning = RecapTuning.standard
        slowTuning.countUpSeconds = 10
        #expect(numberValue(page: page, elapsedSeconds: 1.2, tuning: .standard) == 1234)
        #expect(numberValue(page: page, elapsedSeconds: 1.2, tuning: slowTuning) < 1234)
    }

    @Test func transitionProgressEasesFromZeroToOne() {
        #expect(recapTransitionProgress(elapsedSeconds: 0, transitionSeconds: 0.6) == 0)
        #expect(recapTransitionProgress(elapsedSeconds: 0.5, transitionSeconds: 1) == 0.5)
        #expect(recapTransitionProgress(elapsedSeconds: 0.6, transitionSeconds: 0.6) == 1)
        #expect(recapTransitionProgress(elapsedSeconds: 5, transitionSeconds: 0.6) == 1)
        #expect(recapTransitionProgress(elapsedSeconds: -1, transitionSeconds: 0.6) == 0)
        // 始めはゆっくり動く (同じ秒数の割合より進み具合が小さい)
        #expect(recapTransitionProgress(elapsedSeconds: 0.25, transitionSeconds: 1) < 0.25)
        #expect(recapTransitionProgress(elapsedSeconds: 0, transitionSeconds: 0) == 1)
    }

    /// 切り替わりの始め (0 秒) は前のページの絵
    @Test func transitionStartsFromPreviousPage() {
        let appearance = transitionAppearance(elapsedSeconds: 0)
        #expect(appearance.backgroundColor == black)
        #expect(appearance.heroElements.first { $0.element.id == "panel" }?.element.frame == CGRect(x: 0, y: 0, width: 0.25, height: 0.25))
        #expect(appearance.heroElements.first { $0.element.id == "onlyFrom" }?.opacity == 1)
        #expect(appearance.heroElements.first { $0.element.id == "onlyTo" }?.opacity == 0)
        #expect(appearance.contentOpacity == 0)
        #expect(appearance.previousContentOpacity == 1)
    }

    /// 切り替わりの秒数がたつと次のページの絵になる
    @Test func transitionEndsAtCurrentPage() {
        let appearance = transitionAppearance(elapsedSeconds: 1)
        #expect(appearance.backgroundColor == white)
        #expect(appearance.heroElements.first { $0.element.id == "panel" }?.element == toPage.elements[0])
        #expect(appearance.heroElements.first { $0.element.id == "onlyFrom" }?.opacity == 0)
        #expect(appearance.heroElements.first { $0.element.id == "onlyTo" }?.opacity == 1)
        #expect(appearance.contentOpacity == 1)
        #expect(appearance.previousContentOpacity == 0)
    }

    /// 切り替わりの途中は、同じ id の要素の位置・大きさ・角の丸み・色と背景色が、前後のページの間の値になる
    @Test func transitionMiddleIsBetweenPages() {
        let appearance = transitionAppearance(elapsedSeconds: 0.5)
        let gray = RecapColor(red: 0.5, green: 0.5, blue: 0.5)
        #expect(appearance.backgroundColor == gray)
        #expect(
            appearance.heroElements.first { $0.element.id == "panel" }?.element
                == RecapHeroElement(id: "panel", kind: .roundedRectangle(cornerRadius: 0.25), frame: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), color: gray)
        )
        #expect(appearance.contentOpacity == 0.5)
    }

    /// ページの切り替わりの秒数 (調整する値) を変えると、同じ秒数でも絵が変わる
    @Test func pageTransitionSecondsChangesAppearance() {
        var slowTuning = RecapTuning.standard
        slowTuning.pageTransitionSeconds = 4
        #expect(transitionAppearance(elapsedSeconds: 1).backgroundColor == white)
        #expect(transitionAppearance(elapsedSeconds: 1, tuning: slowTuning).backgroundColor != white)
    }

    /// 同じ秒数を渡せば同じ絵になる
    @Test func sameSecondsGiveSameAppearance() {
        #expect(transitionAppearance(elapsedSeconds: 0.3) == transitionAppearance(elapsedSeconds: 0.3))
    }

    /// 前のページが無い時 (振り返りを開いて最初のページ) は、切り替わりを見せずにそのページの絵を出す
    @Test func firstPageHasNoTransition() {
        let appearance = recapFrameAppearance(pages: [toPage], position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: 0), tuning: oneSecondTransitionTuning)
        #expect(appearance.backgroundColor == white)
        #expect(appearance.heroElements.map(\.opacity) == [1, 1])
        #expect(appearance.contentOpacity == 1)
        #expect(appearance.previousContentOpacity == 0)
    }

    /// 前のページの番号がページの範囲の外 (ページの数と同じ番号) の時は、切り替わりの途中の秒数でも、切り替わりを見せずにそのページの絵を出す
    @Test func outOfRangePreviousPageHasNoTransition() {
        let appearance = recapFrameAppearance(pages: [toPage], position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: 1, elapsedSeconds: 0.5), tuning: oneSecondTransitionTuning)
        #expect(appearance.backgroundColor == white)
        #expect(appearance.heroElements.map(\.opacity) == [1, 1])
        #expect(appearance.contentOpacity == 1)
        #expect(appearance.previousContentOpacity == 0)
    }

    /// 棒の高さは、いちばん多い月を 1 とした割合
    @Test func monthlyBarHeightRatioIsRelativeToBusiestMonth() {
        let monthlyCounts = [2, 8, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 1) == 1)
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 0) == 0.25)
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 3) == 0)
    }

    /// 12 個に足りない一覧の、足りない月 (一覧の数と同じ番号と最後の月) は 0
    @Test func monthlyBarHeightRatioIsZeroForMissingMonths() {
        let monthlyCounts = [3, 6]
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 1) == 1)
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 2) == 0)
        #expect(monthlyBarHeightRatio(monthlyCounts: monthlyCounts, monthIndex: 11) == 0)
    }

    /// 空の一覧と、どの月も 0 枚の一覧は、0 で割らずに 0
    @Test func monthlyBarHeightRatioIsZeroWithoutPhotos() {
        #expect(monthlyBarHeightRatio(monthlyCounts: [], monthIndex: 0) == 0)
        #expect(monthlyBarHeightRatio(monthlyCounts: Array(repeating: 0, count: 12), monthIndex: 5) == 0)
    }

    /// ページ 1 の数字は、ページ 2 の同じ id の数字へ動く。ページ 1 の傾いた四角はページ 2 に無い (モックのページ 2 に四角が無いため、切り替わりで消えていく)
    @Test func photoCountPagesShareNumberHeroElement() {
        #expect(PhotoCountPage(year: 2026, photoCount: 10).heroElements(elapsedSeconds: 0, tuning: .standard).map(\.id).sorted() == [recapPanelHeroElementID, recapPhotoCountHeroElementID].sorted())
        #expect(MonthlyPhotoCountPage(year: 2026, monthlyCounts: Array(repeating: 1, count: 12)).heroElements(elapsedSeconds: 0, tuning: .standard).map(\.id) == [recapPhotoCountHeroElementID])
    }

    @Test func busiestMonthIsMonthWithMostPhotos() {
        #expect(busiestMonth(monthlyCounts: [1, 2, 3, 0, 0, 0, 0, 0, 0, 0, 0, 9]) == 12)
        #expect(busiestMonth(monthlyCounts: [5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]) == 1)
    }

    /// 同じ枚数の月が並ぶ時は早い月
    @Test func busiestMonthPrefersEarlierMonthOnTie() {
        #expect(busiestMonth(monthlyCounts: [0, 4, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0]) == 2)
    }

    /// どの月も 0 枚の時と、空の一覧の時は無い
    @Test func busiestMonthIsNilWithoutPhotos() {
        #expect(busiestMonth(monthlyCounts: Array(repeating: 0, count: 12)) == nil)
        #expect(busiestMonth(monthlyCounts: []) == nil)
    }
}

/// page の elapsedSeconds 秒の時点の、写真の枚数の数字の値。数字が無い時は -1
private func numberValue(page: PhotoCountPage, elapsedSeconds: Double, tuning: RecapTuning) -> Int {
    for element in page.heroElements(elapsedSeconds: elapsedSeconds, tuning: tuning) where element.id == recapPhotoCountHeroElementID {
        if case .number(let value, _, _) = element.kind {
            return value
        }
    }
    return -1
}
