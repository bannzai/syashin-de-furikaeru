import CoreGraphics
import Foundation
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

/// 振り返りの画面を触って離した時に何をするか (recapTouchTarget) のテスト。ページのボタンは写真の枠とページを送る操作より優先する
struct RecapTouchTargetTests {
    /// iPhone 17 の画面の大きさ (ポイント)
    private let size = CGSize(width: 402, height: 874)

    /// 12 枚の 12 選のページ (写真は 1〜12 月の 10 日に撮った写真)
    private var yearHighlightsPage: YearHighlightsPage {
        YearHighlightsPage(
            year: 2026,
            highlights: (0..<12).map { index in
                PhotoEvaluation(
                    assetLocalIdentifier: "photo-\(index)",
                    score: 100 - index,
                    awardTitle: "賞",
                    comment: "講評",
                    evaluatedAt: .distantPast,
                    capturedAt: tokyoCalendar.date(from: DateComponents(year: 2026, month: index + 1, day: 10, hour: 12))!
                )
            },
            monthlyEvaluations: Array(repeating: [], count: 12),
            calendar: tokyoCalendar,
            photoImages: [:]
        )
    }

    /// 12 選のページの「写真を入れ替える」の位置 (画面の下。2026-12-12 に simtunnel の iPhone 17 で測った位置)
    private let swapButtonFrame = CGRect(x: 22, y: 772, width: 358, height: 52)

    /// 写真の枠の中心 (ページの絵の座標)
    private func slotCenter(index: Int) -> CGPoint {
        let frame = YearHighlightsPage.photoFrame(index: index, count: 12, size: size)
        return CGPoint(x: frame.midX * size.width, y: frame.midY * size.height)
    }

    /// ボタンの上の短いタップは、ボタンのどこを押しても (左の端・右の端・まん中) ボタンの操作を返し、ページを送らない
    @Test func shortTapOnButtonPerformsAction() {
        for location in [CGPoint(x: 23, y: 798), CGPoint(x: 201, y: 798), CGPoint(x: 379, y: 823)] {
            #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: location, location: location, size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .pageAction(.swapYearHighlight))
        }
    }

    /// ボタンが写真の枠に重なっている時も、重なったところの短いタップはボタンの操作を返す (ボタンが勝つ)
    @Test func buttonWinsOverPhotoFrame() {
        let center = slotCenter(index: 0)
        #expect(
            recapTouchTarget(page: yearHighlightsPage, startLocation: center, location: center, size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20)], contentOpacity: 1)
                == .pageAction(.swapYearHighlight)
        )
    }

    /// ボタンのすぐ外 (上・左・右に 1 ポイント外) の短いタップは、ボタンの操作を返さず、枠でもなければページを送る・戻す
    @Test func shortTapJustOutsideButtonTurnsPage() {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 770), location: CGPoint(x: 300, y: 770), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.showNextPage))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 21, y: 798), location: CGPoint(x: 21, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.showPreviousPage))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 381, y: 798), location: CGPoint(x: 381, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.showNextPage))
    }

    /// 12 選のページの写真の枠の短いタップは、その枠を返す。ボタンの位置が分からない時 (空) も枠は選べる
    @Test func shortTapOnPhotoFrameReturnsSlot() {
        for index in [0, 5, 11] {
            #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: index), location: slotCenter(index: index), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .yearHighlightSlot(index))
            #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: index), location: slotCenter(index: index), size: size, pressedSeconds: 0.1, actionFrames: [:], contentOpacity: 1) == .yearHighlightSlot(index))
        }
    }

    /// 12 選のページが現れ切っていない時 (濃さが半分より薄い) は、写真の枠を短くタップしても枠を返さず、ほかの場所と同じにページを送る・戻す。半分以上見えていれば枠を返す
    @Test func faintPhotoFrameIsIgnored() {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: 0), location: slotCenter(index: 0), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 0.49) == .page(.showPreviousPage))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: 11), location: slotCenter(index: 11), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 0.49) == .page(.showNextPage))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: 11), location: slotCenter(index: 11), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 0.5) == .yearHighlightSlot(11))
    }

    /// ボタンの上で触れて離した時は、長押し (recapTapMaximumSeconds 秒以上) でもボタンの操作を返す (SwiftUI の Button と同じ)
    @Test func longPressOnButtonPerformsAction() {
        for pressedSeconds in [recapTapMaximumSeconds, 1, 5] {
            #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 201, y: 798), location: CGPoint(x: 201, y: 798), size: size, pressedSeconds: pressedSeconds, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .pageAction(.swapYearHighlight))
        }
    }

    /// ボタンの外の長押しは、写真の枠の上でもページを変えない (止めていただけ)
    @Test func longPressOutsideButtonChangesNothing() {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: slotCenter(index: 0), location: slotCenter(index: 0), size: size, pressedSeconds: recapTapMaximumSeconds, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.none))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 770), location: CGPoint(x: 300, y: 770), size: size, pressedSeconds: 1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.none))
    }

    /// ボタンの無いページでは、前のページで測ったボタンの位置が残っていても、その位置の短いタップはページを送る
    @Test func pageWithoutActionIgnoresButtonFrame() {
        #expect(
            recapTouchTarget(page: PhotoCountPage(year: 2026, photoCount: 1_234), startLocation: CGPoint(x: 300, y: 798), location: CGPoint(x: 300, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1)
                == .page(.showNextPage)
        )
    }

    /// 最後のページの 2 つのボタンは、触れて離した所のボタンの操作 (左は画像、右は動画の共有) を返す。片方で触れてもう片方で離した時は、どちらの操作もしない
    @Test func shareButtonsOnLastPage() {
        let target = { (startX: CGFloat, endX: CGFloat) in
            recapTouchTarget(
                page: ShareSummaryPage(year: 2026, photoCount: 0, monthlyCounts: Array(repeating: 0, count: 12), placeCount: 0, highlights: [], photoImages: [:]),
                startLocation: CGPoint(x: startX, y: 790),
                location: CGPoint(x: endX, y: 790),
                size: size,
                pressedSeconds: 0.1,
                actionFrames: [.shareSummaryImage: CGRect(x: 22, y: 772, width: 174, height: 52), .shareVideo: CGRect(x: 206, y: 772, width: 174, height: 52)],
                contentOpacity: 1
            )
        }
        #expect(target(100, 100) == .pageAction(.shareSummaryImage))
        #expect(target(300, 300) == .pageAction(.shareVideo))
        #expect(target(100, 300) == .page(.none))
        #expect(target(300, 100) == .page(.none))
    }

    /// 最後のページの切り替えの行は、その行で触れて離した時に切り替えの操作を返し、行の外 (下の共有のボタン) で離した時はどちらの操作もしない
    @Test func placesAndPeopleToggleOnLastPage() {
        let target = { (startY: CGFloat, endY: CGFloat) in
            recapTouchTarget(
                page: ShareSummaryPage(year: 2026, photoCount: 0, monthlyCounts: Array(repeating: 0, count: 12), placeCount: 0, highlights: [], photoImages: [:]),
                startLocation: CGPoint(x: 100, y: startY),
                location: CGPoint(x: 100, y: endY),
                size: size,
                pressedSeconds: 0.1,
                actionFrames: [
                    .toggleSharedPlacesAndPeople: CGRect(x: 22, y: 724, width: 358, height: 44),
                    .shareSummaryImage: CGRect(x: 22, y: 772, width: 174, height: 52),
                    .shareVideo: CGRect(x: 206, y: 772, width: 174, height: 52),
                ],
                contentOpacity: 1
            )
        }
        #expect(target(740, 740) == .pageAction(.toggleSharedPlacesAndPeople))
        #expect(target(790, 790) == .pageAction(.shareSummaryImage))
        #expect(target(740, 790) == .page(.none))
    }

    /// ボタンがまだ現れ切っていない時 (ページに着いた直後で濃さが半分より薄い) は、ボタンの位置を触ってもボタンの操作を返さず、ほかの場所と同じにページを送る・戻す
    @Test(arguments: [0, 0.019, 0.49])
    func faintButtonIsIgnored(contentOpacity: Double) {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 798), location: CGPoint(x: 300, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: contentOpacity) == .page(.showNextPage))
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 100, y: 798), location: CGPoint(x: 100, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: contentOpacity) == .page(.showPreviousPage))
    }

    /// ボタンが半分以上見えていれば、ボタンの位置のタップはボタンの操作を返す
    @Test(arguments: [0.5, 1])
    func visibleButtonIsPressed(contentOpacity: Double) {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 798), location: CGPoint(x: 300, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: contentOpacity) == .pageAction(.swapYearHighlight))
    }

    /// ボタンの外で触れてボタンの上で離した時は、ボタンの操作を返さない (SwiftUI の Button と同じ)
    @Test func touchStartedOutsideButtonDoesNotPerformAction() {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 700), location: CGPoint(x: 300, y: 798), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.showNextPage))
    }

    /// ボタンの上で触れてボタンの外で離した時は、ボタンの操作もページの送り戻しもしない (指を外して取り消した)
    @Test func touchMovedOffButtonCancels() {
        #expect(recapTouchTarget(page: yearHighlightsPage, startLocation: CGPoint(x: 300, y: 798), location: CGPoint(x: 300, y: 700), size: size, pressedSeconds: 0.1, actionFrames: [.swapYearHighlight: swapButtonFrame], contentOpacity: 1) == .page(.none))
    }
}
