import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers

@testable import SyashinDeFurikaeru

/// content を幅 width・高さ height ポイントの画面として 3 倍のピクセルで描き、一時フォルダの recap-page-snapshots に fileName の PNG で書く。
/// 書き出した画像は CI (ci-test.yml) が振り返りのページの画像と一緒に artifact に上げ、見た目を確かめるのに使う
@MainActor func writeHomeSnapshot(content: some View, width: CGFloat, height: CGFloat, fileName: String) throws -> URL {
    // 3: iPhone の画面の倍率
    let scale: CGFloat = 3
    let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var image: CGImage?
    ImageRenderer(content: content.frame(width: width, height: height)).render(rasterizationScale: scale) { _, draw in
        guard
            let context = CGContext(
                data: nil,
                width: Int(width * scale),
                height: Int(height * scale),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return }
        context.scaleBy(x: scale, y: scale)
        draw(context)
        image = context.makeImage()
    }
    let fileURL = directory.appending(path: fileName)
    let pngData = NSMutableData()
    guard let image, let destination = CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil) else {
        throw RecapPageImageError.renderFailed
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw RecapPageImageError.encodeFailed
    }
    try (pngData as Data).write(to: fileURL, options: .atomic)
    return fileURL
}

/// 最初の画面の、スクロールとナビゲーションを除いた並び (ImageRenderer は ScrollView と NavigationStack の中身を描かないため)。上の余白 topInset は状態の表示とナビゲーションバーの高さ
private struct HomeScreenSnapshot: View {
    /// 状態の表示とナビゲーションバーの高さ (ポイント)
    let topInset: CGFloat
    /// 「残りの写真からも選ぶ」を出すか
    let showsContinue: Bool

    /// RootView と同じ並び (RecapHomeScreenLayout) に、RecapHomeView のボタンの見た目の見本を入れて描く
    var body: some View {
        RecapHomeScreenLayout(year: 2026, isShowingWaiting: false, waitingMinHeight: 0) {
            // 12: RecapHomeView のボタンの間隔
            VStack(spacing: 12) {
                Text("Start recap")
                    .modifier(RecapCapsuleButtonLabel(style: .filled))
                if showsContinue {
                    Text("Pick from more photos")
                        .modifier(RecapCapsuleButtonLabel(style: .outlined))
                }
            }
        }
        .padding(.top, topInset)
        .foregroundStyle(RecapColor.ink.color)
        .background(RecapColor.lime.color)
    }
}

/// 最初の画面と、AI が写真を選ぶのを待つ間の画面を画像に書き出すテスト。書き出した画像は CI の artifact で見る
@MainActor
struct RecapHomeSnapshotTests {
    /// 待つ間の画面を、進み具合 0%・50%・100% と、動きを控えた時 (同じ進み具合で、文が入れ替わる前の時間だけ違う 2 枚) で書き出す
    @Test(arguments: [0.0, 0.5, 1.0])
    func writesWaitingScreen(progress: Double) throws {
        registerRecapFonts()
        for (reducesMotion, elapsedSeconds) in [(false, RecapTuning.standard.waitingFlipSeconds * 0.3), (true, 0), (true, 1)] {
            // 402 × 874: iPhone 17 の画面。上の 60 と下の 80: 状態の表示と、下の「やめる」の分の見当
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeHomeSnapshot(
                        content: RecapWaitingContent(elapsedSeconds: elapsedSeconds, flipSeconds: RecapTuning.standard.waitingFlipSeconds, messageSeconds: RecapTuning.standard.waitingMessageSeconds, progress: progress, slotCount: 12, reducesMotion: reducesMotion)
                            .padding(recapMockSideMargin)
                            .padding(.top, 60)
                            .padding(.bottom, 80)
                            .background(RecapColor.lime.color),
                        width: 402,
                        height: 874,
                        fileName: String(format: "home-waiting-%03d-%@-%02d.png", Int(progress * 100), reducesMotion ? "reduced" : "motion", Int(elapsedSeconds))
                    ).path()
                )
            )
        }
    }

    /// 待つ間の画面の絵は、動きを控えた時は時間がたっても変わらず (0 秒と 1 秒の画像が同じ。1 秒は文が入れ替わる前)、進み具合 0%・50%・100% で変わる。動かす時は 0 秒と 1 秒で変わる
    @Test func waitingScreenImageFollowsProgressAndReducedMotion() throws {
        registerRecapFonts()
        /// 進み具合 progress・経過の秒数 elapsedSeconds・動きを控えるか reducesMotion の待つ間の画面を PNG に書き出し、その中身を返す
        func image(progress: Double, elapsedSeconds: Double, reducesMotion: Bool) throws -> Data {
            try Data(
                contentsOf: writeHomeSnapshot(
                    content: RecapWaitingContent(elapsedSeconds: elapsedSeconds, flipSeconds: RecapTuning.standard.waitingFlipSeconds, messageSeconds: RecapTuning.standard.waitingMessageSeconds, progress: progress, slotCount: 12, reducesMotion: reducesMotion)
                        .padding(recapMockSideMargin)
                        .background(RecapColor.lime.color),
                    // 402: iPhone 17 の幅。700: 束・枠・文が入り、書き出しの時間を短くする高さの見当 (絵を比べるだけで、画面の大きさに合わせる必要は無い)
                    width: 402,
                    height: 700,
                    fileName: "home-waiting-compare-\(Int(progress * 100))-\(Int(elapsedSeconds))-\(reducesMotion).png"
                )
            )
        }
        #expect(try image(progress: 0.5, elapsedSeconds: 0, reducesMotion: true) == image(progress: 0.5, elapsedSeconds: 1, reducesMotion: true))
        #expect(try image(progress: 0.5, elapsedSeconds: 0, reducesMotion: false) != image(progress: 0.5, elapsedSeconds: 1, reducesMotion: false))
        #expect(try Set([0.0, 0.5, 1.0].map { try image(progress: $0, elapsedSeconds: 0, reducesMotion: true) }).count == 3)
    }

    /// 待つ間の画面の高さは、収まる時 (iPhone 17 で標準の文字) は見える高さちょうどで、収まらない時 (iPhone SE で いちばん大きな文字) は見える高さより高くなり、スクロールで「やめる」まで届く (画面の高さに押し込めて「やめる」を画面の外に出さない)
    @Test func waitingScreenGrowsBeyondVisibleHeightWhenTextIsLargest() {
        registerRecapFonts()
        /// 幅 width・見える高さ visibleHeight・文字の大きさ dynamicTypeSize の時に、待つ間の画面を出した最初の画面の中身が要る高さ
        func height(width: CGFloat, visibleHeight: CGFloat, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
            UIHostingController(
                rootView: RecapHomeScreenLayout(year: 2026, isShowingWaiting: true, waitingMinHeight: visibleHeight) {
                    RecapWaitingView(progress: 0.5, slotCount: 12, flipSeconds: RecapTuning.standard.waitingFlipSeconds, messageSeconds: RecapTuning.standard.waitingMessageSeconds, canStop: true, onStop: {})
                }
                .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            .sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
        }
        // 874 - 59 - 34: iPhone 17 の画面から状態の表示と下の余白を除いた高さ (待つ間はナビゲーションバーを隠す)
        // 1: 中身の高さを画面の画素 (1 / 3 ポイント) に合わせた丸めの分 (CI の実測は 781.33)
        #expect(abs(height(width: 402, visibleHeight: 874 - 59 - 34, dynamicTypeSize: .large) - (874 - 59 - 34)) < 1)
        // 667 - 20: iPhone SE の画面から状態の表示を除いた高さ
        #expect(height(width: 375, visibleHeight: 667 - 20, dynamicTypeSize: .accessibility5) > 667 - 20)
    }

    /// RecapAtLeastHeightLayout は、中身が縮められる時と中身が低い時は minHeight にし、中身が minHeight より高さを要る時は中身の高さにする。minHeight が nil の時は中身の高さのまま
    @Test func atLeastHeightLayoutTakesLargerOfMinHeightAndContent() {
        /// 幅 375 で、minHeight の RecapAtLeastHeightLayout に content を入れた時の高さ
        func height(minHeight: CGFloat?, content: some View) -> CGFloat {
            UIHostingController(rootView: RecapAtLeastHeightLayout(minHeight: minHeight) { content })
                .sizeThatFits(in: CGSize(width: 375, height: CGFloat.greatestFiniteMagnitude)).height
        }
        #expect(height(minHeight: 100, content: Color.clear) == 100)
        #expect(height(minHeight: 100, content: Color.clear.frame(height: 50)) == 100)
        #expect(height(minHeight: 100, content: Color.clear.frame(height: 300)) == 300)
        #expect(height(minHeight: nil, content: Color.clear.frame(height: 50)) == 50)
    }

    /// 最初の画面を、iPhone 17 の大きさと小さい画面 (iPhone SE の 375 × 667) で、標準と大きい文字の大きさで書き出す
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility2, .accessibility5])
    func writesHomeScreen(dynamicTypeSize: DynamicTypeSize) throws {
        registerRecapFonts()
        // (402, 874, 103): iPhone 17 の画面と、状態の表示 (59) とナビゲーションバー (44) の高さ。(375, 667, 64): iPhone SE の画面と、状態の表示 (20) とナビゲーションバー (44)
        for (width, height, topInset) in [(CGFloat(402), CGFloat(874), CGFloat(103)), (375, 667, 64)] {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeHomeSnapshot(
                        content: HomeScreenSnapshot(topInset: topInset, showsContinue: true).environment(\.dynamicTypeSize, dynamicTypeSize),
                        width: width,
                        height: height,
                        fileName: "home-\(Int(width))x\(Int(height))-\(dynamicTypeSize).png"
                    ).path()
                )
            )
        }
    }

    /// 小さい画面 (iPhone SE の幅 375) でいちばん大きな文字の時の最初の画面を、スクロールした先まで含めた全体の高さで書き出す (最後までスクロールした時にボタンが出て文が重ならないことを画像で見るため)
    @Test func writesWholeHomeScreenForLargestTextOnSmallScreen() throws {
        registerRecapFonts()
        let content = HomeScreenSnapshot(topInset: 64, showsContinue: true).environment(\.dynamicTypeSize, .accessibility5)
        #expect(
            FileManager.default.fileExists(
                atPath: try writeHomeSnapshot(
                    content: content,
                    width: 375,
                    height: UIHostingController(rootView: content).sizeThatFits(in: CGSize(width: 375, height: CGFloat.greatestFiniteMagnitude)).height,
                    fileName: "home-375-accessibility5-whole.png"
                ).path()
            )
        )
    }

    /// 最初の画面の中身 (年と束・札・ボタン 2 つ) の高さを、iPhone 17 と iPhone SE の幅で文字の大きさごとに計る。
    /// iPhone 17 の標準の文字の大きさでは、スクロールせずに画面に収まる (札とボタンが最初から見える)
    @Test func homeFitsIPhone17WithoutScrolling() {
        registerRecapFonts()
        var heights: [String] = []
        for width in [CGFloat(402), 375] {
            for dynamicTypeSize in DynamicTypeSize.allCases {
                let height = UIHostingController(
                    rootView: HomeScreenSnapshot(topInset: 0, showsContinue: true).environment(\.dynamicTypeSize, dynamicTypeSize)
                )
                .sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
                heights.append("\(Int(width))-\(dynamicTypeSize)=\(Int(height))")
                if width == 402 && dynamicTypeSize == .large {
                    // 874 - 59 (状態の表示) - 44 (ナビゲーションバー) - 34 (下の余白): iPhone 17 の画面のうち中身に使える高さ
                    #expect(height <= 874 - 59 - 44 - 34)
                }
            }
        }
        print("HOME_HEIGHTS \(heights.joined(separator: " "))")
    }
}
