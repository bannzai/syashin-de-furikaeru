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
struct HomeScreenSnapshot: View {
    /// 状態の表示とナビゲーションバーの高さ (ポイント)
    let topInset: CGFloat
    /// 「残りも選んでから見る」と補足を出すか
    let showsContinue: Bool

    /// RootView と同じ並び (RecapHomeScreenLayout) に、RecapHomeView と同じボタンの並び (RecapHomeButtons) を入れて描く
    var body: some View {
        // 5: 最初の画面の動き (年の数え上げ・束の落下・ボタンの弾み) が終わった後の秒数
        RecapHomeScreenLayout(hero: RecapHomeHero(year: 2026, elapsedSeconds: 5, reducesMotion: false), isShowingWaiting: false, waitingMinHeight: 0) {
            RecapHomeButtons(isLoadingRecap: false, showsContinue: showsContinue, isContinueEnabled: true, animatesStartButton: false, onStart: {}, onContinue: {})
        }
        .padding(.top, topInset)
        .foregroundStyle(RecapColor.ink.color)
        .background(RecapColor.lime.color)
    }
}

/// 最初の画面と、AI が写真を選ぶのを待つ間の画面を画像に書き出すテスト。書き出した画像は CI の artifact で見る
@MainActor
struct RecapHomeSnapshotTests {
    /// 待つ間の画面を、進み具合 0%・50%・100% で、読んだ写真がまだ無い時 (色の四角) と写真がある時、動かす時と動きを控えた時、読み終えた後 (「できた！」が弾んだ後) で書き出す
    @Test(arguments: [0.0, 0.5, 1.0])
    func writesWaitingScreen(progress: Double) throws {
        registerRecapFonts()
        let photos = samplePhotoImages()
        // 0.3 と 2.5: 流れる途中の 2 つの時点。1: 動きを控えた時に写真が入れ替わる前。3 と 2.5: 待ち始めて 3 秒、読み終えてから 2.5 秒 (「できた！」が弾み終えた後)
        for (name, elapsedSeconds, finishedElapsedSeconds, images, reducesMotion) in [
            ("colors-motion", 0.3, nil, [CGImage](), false),
            ("photos-motion", 2.5, nil, photos, false),
            ("photos-reduced", 1, nil, photos, true),
            ("photos-finished", 3, 2.5, photos, false),
        ] as [(String, Double, Double?, [CGImage], Bool)] {
            // 402 × 781: iPhone 17 の画面から状態の表示 (59) と下の余白 (34) を除いた高さ。下の 60: 「やめる」の分の見当
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeHomeSnapshot(
                        content: RecapWaitingContent(
                            elapsedSeconds: elapsedSeconds,
                            finishedElapsedSeconds: finishedElapsedSeconds,
                            flipSeconds: RecapTuning.standard.waitingFlipSeconds,
                            messageSeconds: RecapTuning.standard.waitingMessageSeconds,
                            progress: finishedElapsedSeconds == nil ? progress : 1,
                            images: images,
                            reducesMotion: reducesMotion
                        )
                        .padding(.bottom, 60)
                        .background(RecapColor.lime.color),
                        width: 402,
                        height: 781,
                        fileName: String(format: "home-waiting-%03d-%@.png", Int(progress * 100), name)
                    ).path()
                )
            )
        }
    }

    /// 最初の画面の動き (年の数え上げ・束の落下と揺れ・ボタンの弾み) を、時点ごとの絵として書き出す。動きを確かめるコマ送りに使う
    @Test(arguments: [0.0, 0.3, 0.6, 0.9, 1.2, 2.0])
    func writesHomeLaunchFrames(elapsedSeconds: Double) throws {
        registerRecapFonts()
        #expect(
            FileManager.default.fileExists(
                atPath: try writeHomeSnapshot(
                    content: RecapHomeScreenLayout(hero: RecapHomeHero(year: 2026, elapsedSeconds: elapsedSeconds, reducesMotion: false), isShowingWaiting: false, waitingMinHeight: 0) {
                        Text("Start recap")
                            .modifier(RecapCapsuleButtonLabel(style: .filled))
                            .scaleEffect(recapHomeLaunchButtonScale(elapsedSeconds: elapsedSeconds, reducesMotion: false))
                    }
                    .padding(.top, 103)
                    .foregroundStyle(RecapColor.ink.color)
                    .background(RecapColor.lime.color),
                    // 402 × 874 と上の 103: iPhone 17 の画面と、状態の表示とナビゲーションバーの高さ
                    width: 402,
                    height: 874,
                    fileName: String(format: "home-launch-%04d.png", Int(elapsedSeconds * 1000))
                ).path()
            )
        )
    }

    /// 待つ間の画面の絵は、動きを控えた時は写真が入れ替わる前 (0 秒と 1 秒) は変わらず、進み具合 0%・50%・100% で変わる (下から満ちる色)。動かす時は 0 秒と 1 秒で変わる (写真が流れる)
    @Test func waitingScreenImageFollowsProgressAndReducedMotion() throws {
        registerRecapFonts()
        /// 進み具合 progress・経過の秒数 elapsedSeconds・動きを控えるか reducesMotion の待つ間の画面を PNG に書き出し、その中身を返す
        func image(progress: Double, elapsedSeconds: Double, reducesMotion: Bool) throws -> Data {
            try Data(
                contentsOf: writeHomeSnapshot(
                    content: RecapWaitingContent(
                        elapsedSeconds: elapsedSeconds,
                        finishedElapsedSeconds: nil,
                        flipSeconds: RecapTuning.standard.waitingFlipSeconds,
                        messageSeconds: RecapTuning.standard.waitingMessageSeconds,
                        progress: progress,
                        images: [],
                        reducesMotion: reducesMotion
                    )
                    .background(RecapColor.lime.color),
                    // 402: iPhone 17 の幅。700: 流れる写真・文が入り、書き出しの時間を短くする高さの見当 (絵を比べるだけで、画面の大きさに合わせる必要は無い)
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
                rootView: RecapHomeScreenLayout(hero: RecapHomeHero(year: 2026, elapsedSeconds: 0, reducesMotion: true), isShowingWaiting: true, waitingMinHeight: visibleHeight) {
                    RecapWaitingView(progress: 0.5, images: [], flipSeconds: RecapTuning.standard.waitingFlipSeconds, messageSeconds: RecapTuning.standard.waitingMessageSeconds, phase: .evaluating, onStop: {})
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

    /// 待つ間の画面 (RecapWaitingView) を段ごとに PNG に書き出す (目で見て PR に貼るため。このテストが確かめるのは書き出せたことだけ)。
    /// 段ごとに出すものの分かれ道は recapWaitingPhaseAfterEvaluation の単体テスト (RecapWaitingTests) が確かめる
    @Test(arguments: [RecapWaitingPhase.evaluating, .finished, .opening])
    func writesWaitingViewForEachPhase(phase: RecapWaitingPhase) throws {
        registerRecapFonts()
        #expect(
            FileManager.default.fileExists(
                atPath: try writeHomeSnapshot(
                    // 0.5: 評価の途中の進み具合の見当
                    content: RecapWaitingView(progress: 0.5, images: [], flipSeconds: RecapTuning.standard.waitingFlipSeconds, messageSeconds: RecapTuning.standard.waitingMessageSeconds, phase: phase, onStop: {})
                        .background(RecapColor.lime.color),
                    // (402, 874): iPhone 17 の画面の大きさ
                    width: 402,
                    height: 874,
                    fileName: "home-waiting-phase-\(phase).png"
                ).path()
            )
        )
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

    /// 最初の画面を、iPhone 17 の大きさと小さい画面 (iPhone SE の 375 × 667) で、標準と大きい文字の大きさで、英語と日本語で書き出す
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility2, .accessibility5])
    func writesHomeScreen(dynamicTypeSize: DynamicTypeSize) throws {
        registerRecapFonts()
        // (402, 874, 103): iPhone 17 の画面と、状態の表示 (59) とナビゲーションバー (44) の高さ。(375, 667, 64): iPhone SE の画面と、状態の表示 (20) とナビゲーションバー (44)
        for (width, height, topInset) in [(CGFloat(402), CGFloat(874), CGFloat(103)), (375, 667, 64)] {
            for language in ["en", "ja"] {
                #expect(
                    FileManager.default.fileExists(
                        atPath: try writeHomeSnapshot(
                            content: HomeScreenSnapshot(topInset: topInset, showsContinue: true)
                                .environment(\.dynamicTypeSize, dynamicTypeSize)
                                .environment(\.locale, Locale(identifier: language)),
                            width: width,
                            height: height,
                            fileName: "home-\(Int(width))x\(Int(height))-\(dynamicTypeSize)-\(language).png"
                        ).path()
                    )
                )
            }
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

/// アプリに同梱した見本の写真を、ファイル名の順に読み込んで返す
func samplePhotoImages() -> [CGImage] {
    samplePhotoURLs().compactMap { url in
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
    }
}
