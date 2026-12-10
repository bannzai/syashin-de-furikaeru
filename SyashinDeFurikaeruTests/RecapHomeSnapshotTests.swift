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
    let data = NSMutableData()
    guard let image, let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
        throw RecapPageImageError.renderFailed
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw RecapPageImageError.encodeFailed
    }
    try (data as Data).write(to: fileURL, options: .atomic)
    return fileURL
}

/// 最初の画面の、スクロールとナビゲーションを除いた並び (ImageRenderer は ScrollView と NavigationStack の中身を描かないため)。上の余白 topInset は状態の表示とナビゲーションバーの高さ
private struct HomeScreenSnapshot: View {
    /// 状態の表示とナビゲーションバーの高さ (ポイント)
    let topInset: CGFloat
    /// 「残りの写真からも選ぶ」を出すか
    let showsContinue: Bool

    /// RootView と同じ並びで、年と束・写真の扱いの札・ボタンを描く
    var body: some View {
        VStack(spacing: 0) {
            RecapHomeHero(year: 2026)
                .padding(.horizontal, recapMockSideMargin)
            Spacer(minLength: 12)
            RecapPhotoHandlingCard()
                .padding(.horizontal, recapMockSideMargin)
            VStack(spacing: 12) {
                Text("Start recap")
                    .modifier(RecapCapsuleButtonLabel(style: .filled))
                if showsContinue {
                    Text("Pick from more photos")
                        .modifier(RecapCapsuleButtonLabel(style: .outlined))
                }
            }
            .padding(recapMockSideMargin)
        }
        .padding(.top, topInset)
        .foregroundStyle(RecapColor.ink.color)
        .background(RecapColor.lime.color)
    }
}

/// 最初の画面と、AI が写真を選ぶのを待つ間の画面を画像に書き出すテスト。書き出した画像は CI の artifact で見る
@MainActor
struct RecapHomeSnapshotTests {
    /// 待つ間の画面を、進み具合 0%・50%・100% と、動きを控えた時 (同じ進み具合で時間だけ違う 2 枚が同じ絵になる) で書き出す
    @Test(arguments: [0.0, 0.5, 1.0])
    func writesWaitingScreen(progress: Double) throws {
        registerRecapFonts()
        for (reducesMotion, elapsedSeconds) in [(false, RecapTuning.standard.waitingFlipSeconds * 0.3), (true, 0), (true, 10)] {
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
