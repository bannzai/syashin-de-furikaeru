import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// 見比べのための案 B の最初の画面。黒い地に黄緑の年、12 選の色の四角の並び、写真の扱いを 2 × 2 の色の札で見せる
private struct HomeAlternativeB: View {
    /// 状態の表示とナビゲーションバーの高さ
    let topInset: CGFloat

    /// 案 B の並び
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: "Photo Recap")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 18, relativeTo: .headline))
                .foregroundStyle(RecapColor.white.color)
            Text(verbatim: "2026")
                .font(RecapFont.unboundedBlack.font(size: 120, relativeTo: .largeTitle))
                .kerning(-5)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .foregroundStyle(RecapColor.lime.color)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(0..<6, id: \.self) { column in
                            RoundedRectangle(cornerRadius: 8)
                                .fill(RecapColor.photoPlaceholders[(row * 6 + column) % RecapColor.photoPlaceholders.count].color)
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    tile(systemImage: "sparkles", color: .pink, text: "Photos shown to the AI go to Apple's 'Private Cloud Compute'")
                    tile(systemImage: "map.fill", color: .blue, text: "Locations rounded to about 1 km go to Apple's map service")
                }
                GridRow {
                    tile(systemImage: "faceid", color: .lavender, text: "Faces are told apart only on this iPhone")
                    tile(systemImage: "xmark.icloud.fill", color: .orange, text: "There's no developer server")
                }
            }
            Text(verbatim: "Privacy Policy")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 13, relativeTo: .footnote))
                .underline()
                .foregroundStyle(RecapColor.lime.color)
            Text(verbatim: "Start recap")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
                .foregroundStyle(RecapColor.ink.color)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(RecapColor.lime.color))
        }
        .padding(recapMockSideMargin)
        .padding(.top, topInset)
        .background(RecapColor.ink.color)
    }

    /// 色の札 1 枚
    private func tile(systemImage: String, color: RecapColor, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .black))
            Text(verbatim: text)
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 12, relativeTo: .footnote))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(color == .blue ? RecapColor.white.color : RecapColor.ink.color)
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(color.color))
    }
}

/// 見比べのための案 B の待つ間の画面。大きな角の丸い枠が進み具合の分だけ下から黒く満ち、満ちた面の上で色の四角が回りながら跳ねる
private struct WaitingAlternativeB: View {
    /// 待ち始めてからの秒数
    let elapsedSeconds: Double
    /// 進み具合
    let progress: Double

    /// 案 B の絵
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(verbatim: "AI is picking your photos")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 26, relativeTo: .title2))
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height) * 0.8
                let level = side * progress
                let bounce = abs(sin(elapsedSeconds * 3)) * 40
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: side * 0.2).strokeBorder(RecapColor.ink.color, lineWidth: 4)
                    Rectangle().fill(RecapColor.ink.color).frame(height: level)
                        .clipShape(RoundedRectangle(cornerRadius: side * 0.2))
                    RoundedRectangle(cornerRadius: 12)
                        .fill(RecapColor.photoPlaceholders[Int(elapsedSeconds * 2) % RecapColor.photoPlaceholders.count].color)
                        .frame(width: 56, height: 56)
                        .rotationEffect(.degrees(elapsedSeconds * 120))
                        .offset(y: -level - bounce - 8)
                }
                .frame(width: side, height: side)
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            Text(verbatim: "Looking for this year's best shots")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 18, relativeTo: .headline))
        }
        .foregroundStyle(RecapColor.ink.color)
    }
}

/// 最初の画面と待つ間の画面の案 B を、案 A (アプリの実装) と見比べるために書き出す
@MainActor
struct HomeDesignAlternativeTests {
    /// 案 B の最初の画面と、待つ間の画面の進み具合 0%・50%・100% を書き出す
    @Test func writesAlternativeB() throws {
        registerRecapFonts()
        _ = try writeHomeSnapshot(content: HomeAlternativeB(topInset: 103), width: 402, height: 874, fileName: "alt-b-home-402x874.png")
        for progress in [0.0, 0.5, 1.0] {
            _ = try writeHomeSnapshot(
                content: WaitingAlternativeB(elapsedSeconds: 0.4, progress: progress)
                    .padding(recapMockSideMargin)
                    .padding(.top, 60)
                    .padding(.bottom, 80)
                    .background(RecapColor.lime.color),
                width: 402,
                height: 874,
                fileName: "alt-b-waiting-\(Int(progress * 100)).png"
            )
        }
    }
}
