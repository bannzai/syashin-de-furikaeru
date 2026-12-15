import CoreGraphics
import Foundation
import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// 見本の振り返り (3,482 枚の見本の写真ライブラリと同梱した見本の写真) の最後のページから、まとめの画像の 9 つの形と、最後のページの案 2 つを PNG に書き出すテスト。
/// 書き出した画像は CI (ci-test.yml) が artifact (recap-page-snapshots) に上げ、PR に貼って見比べるのに使う。写しは documents/design/2026-12-12-share/
@MainActor
struct RecapShareSnapshotTests {
    /// 見本の振り返りの最後のページ。写真は見本の写真 (CC0)
    private func sampleSharePage() async throws -> ShareSummaryPage {
        registerRecapFonts()
        let photos = await SampleRecapPhotoLibrary(photoCount: 3_482).photos(year: 2026, calendar: tokyoCalendar)
        let highlights = yearHighlights(evaluations: try sampleRecapEvaluations(photos: photos), selectedAssetLocalIdentifiers: nil, highlightCount: RecapTuning.standard.highlightCount)
        return ShareSummaryPage(
            year: 2026,
            photoCount: photos.count,
            monthlyCounts: monthlyPhotoCounts(photos: photos, year: 2026, calendar: tokyoCalendar),
            placeCount: await loadRecapPlaces(photos: photos, year: 2026, calendar: tokyoCalendar, tuning: .standard) { sampleRecapPlaceName(coordinate: $0, placeSet: .mock) }.count,
            highlights: highlights,
            // 600: 書き出す 1080 ピクセルの画像で、いちばん大きい写真の場所 (横 1080) でも粗く見えすぎない見当で、テストの時間を抑える大きさ
            photoImages: Dictionary(
                uniqueKeysWithValues: try highlights.map {
                    ($0.assetLocalIdentifier, try sampleRecapPhotoImage(assetLocalIdentifier: $0.assetLocalIdentifier, monthlyCounts: sampleMonthlyPhotoCounts(photoCount: 3_482), longEdgePixels: 600))
                }
            )
        )
    }

    /// 書き出し先 (一時フォルダの recap-page-snapshots。ほかの見本の画像と同じ artifact に入る)
    private func snapshotDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "recap-page-snapshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// 9 つの形を、共有する大きさ (横 1080) で recap-share-<形>.png に書き出す
    @Test func writesEveryShareLayout() async throws {
        let page = try await sampleSharePage()
        let directory = try snapshotDirectory()
        for layout in RecapShareLayout.allCases {
            #expect(
                FileManager.default.fileExists(
                    atPath: try writeRecapShareImage(layout: layout, page: page, includesPlacesAndPeople: true, tuning: .standard, directory: directory, fileName: "recap-share-\(layout.rawValue).png").path()
                )
            )
        }
    }

    /// 最後のページの案 2 つを、iPhone 17 の画面 (402 × 874 ポイントの 3 倍) で書き出す。
    /// 案 A (design-a-share.png): 選んでいる形を画面の主役の大きさで見せ、横に送って形を替え、下に形の名前・点・共有のボタン (実装した案)。
    /// 案 B (design-b-share.png): 選んでいる形を上に見せ、下に 9 つの形の小さな絵を並べた帯から選ぶ
    @Test func writesLastPageProposals() async throws {
        let page = try await sampleSharePage()
        let directory = try snapshotDirectory()
        // 3: iPhone 17 の画面の 1 ポイントを 3 ピクセルで描く
        let scale: CGFloat = 3
        let size = CGSize(width: 402 * scale, height: 874 * scale)
        for (fileName, content) in [
            ("design-a-share.png", AnyView(proposalA(page: page, size: size, scale: scale))),
            ("design-b-share.png", AnyView(proposalB(page: page, size: size, scale: scale))),
        ] {
            // #expect の中に #require を書くとマクロの展開が入れ子になりビルドできないため、画像を先に取り出す
            let image = try #require(renderRecapImage(content: content, pixelWidth: Int(size.width), pixelHeight: Int(size.height)))
            #expect(FileManager.default.fileExists(atPath: try writeRecapPNG(image: image, directory: directory, fileName: fileName).path()))
        }
    }

    /// 案 A。ページの絵 (見出しと、最初に見せる形 ShareSummaryPage.firstLayout の札) に、入れ物が重ねる形の名前と点、共有のボタンの見た目を足した絵
    private func proposalA(page: ShareSummaryPage, size: CGSize, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            page.backgroundColor.color
            page.content(size: size, elapsedSeconds: recapMotionFinishedSeconds(tuning: .standard), tuning: .standard)
            VStack(spacing: 8 * scale) {
                Text(ShareSummaryPage.firstLayout.name)
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 18 * scale))
                HStack(spacing: 6 * scale) {
                    ForEach(RecapShareLayout.allCases) { layout in
                        Circle().fill(page.foregroundColor.color.opacity(layout == ShareSummaryPage.firstLayout ? 1 : 0.3)).frame(width: 7 * scale, height: 7 * scale)
                    }
                }
            }
            .foregroundStyle(page.foregroundColor.color)
            .frame(width: size.width)
            .offset(y: ShareSummaryPage.previewFrame.maxY * size.height + ShareSummaryPage.layoutNameRowSpacing * scale)
            shareButtonLook(scale: scale)
                .frame(width: size.width, height: size.height - 50 * scale, alignment: .bottom)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// 案 B。上に選んでいる形 (spotlight) を中くらいの大きさで、その下に 9 つの形の小さな絵の帯を並べ、選んでいる形を枠で囲む
    private func proposalB(page: ShareSummaryPage, size: CGSize, scale: CGFloat) -> some View {
        ZStack(alignment: .top) {
            page.backgroundColor.color
            VStack(spacing: 18 * scale) {
                Text("Sum up your year your way")
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 26 * scale))
                    .foregroundStyle(page.foregroundColor.color)
                    .padding(.top, 100 * scale)
                recapShareLayoutView(layout: .spotlight, page: page, includesPlacesAndPeople: false, size: recapShareLayoutFittedSize(layout: .spotlight, areaSize: CGSize(width: 300 * scale, height: 420 * scale)))
                    .clipShape(RoundedRectangle(cornerRadius: 16 * scale))
                HStack(spacing: 8 * scale) {
                    ForEach(RecapShareLayout.allCases.prefix(5)) { layout in
                        recapShareLayoutView(layout: layout, page: page, includesPlacesAndPeople: false, size: recapShareLayoutFittedSize(layout: layout, areaSize: CGSize(width: 66 * scale, height: 90 * scale)))
                            .clipShape(RoundedRectangle(cornerRadius: 6 * scale))
                            .frame(width: 66 * scale, height: 90 * scale)
                            .overlay {
                                if layout == .spotlight {
                                    RoundedRectangle(cornerRadius: 8 * scale).strokeBorder(RecapColor.ink.color, lineWidth: 3 * scale)
                                }
                            }
                    }
                }
            }
            shareButtonLook(scale: scale)
                .frame(width: size.width, height: size.height - 50 * scale, alignment: .bottom)
        }
        .frame(width: size.width, height: size.height)
    }

    /// 入れ物が出す「画像を共有」と「動画を共有」のボタンの見た目 (横に並べた黒い丸い札)
    private func shareButtonLook(scale: CGFloat) -> some View {
        HStack(spacing: 10 * scale) {
            Label("Share image", systemImage: "photo")
                .frame(width: 174 * scale, height: 52 * scale)
                .background(RecapColor.ink.color, in: Capsule())
            Label("Share video", systemImage: "video")
                .frame(width: 174 * scale, height: 52 * scale)
                .background(RecapColor.ink.color, in: Capsule())
        }
        .font(RecapFont.zenKakuGothicNewBlack.font(size: 16 * scale))
        .foregroundStyle(RecapColor.white.color)
    }
}
