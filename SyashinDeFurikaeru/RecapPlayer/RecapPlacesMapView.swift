import SwiftUI

/// 行った場所のページの地図。枠ごとに、黒い地に陸地の形を薄い紫で描き、撮った場所を写真の量に合わせた大きさと濃さの円で塗る。
/// 円は月の順に現れ、ページが出てからの秒数 (elapsedSeconds) だけで絵が決まる (画像の書き出しでも同じ絵になるため)
struct RecapPlacesMapView: View {
    /// 描く地図
    let map: RecapPlacesMap
    /// 地図の全体の大きさ (ポイント)
    let size: CGSize
    /// ページが出てからの秒数
    let elapsedSeconds: Double
    /// 数字が数え上がる秒数。円はこの秒数の間に 1 月から 12 月の順に現れる
    let countUpSeconds: Double

    /// 地図の枠を、それぞれの位置と大きさに並べたもの
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(map.frames.enumerated()), id: \.offset) { _, frame in
                RecapMapFrameView(
                    frame: frame,
                    size: CGSize(width: frame.rect.width * size.width, height: frame.rect.height * size.height),
                    appearance: recapMapMarkAppearance(elapsedSeconds: elapsedSeconds, countUpSeconds: countUpSeconds)
                )
                .offset(x: frame.rect.minX * size.width, y: frame.rect.minY * size.height)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// ページが出てから elapsedSeconds 秒たった時の、月 (1〜12) ごとの円の現れ具合 (0〜1) を返す関数。
/// 数え上がりの進み具合 (recapCountUpProgress) を 12 に分け、1 月の円から順に 1 つ分ずつ現れる。countUpSeconds 秒以降はどの月も 1
nonisolated func recapMapMarkAppearance(elapsedSeconds: Double, countUpSeconds: Double) -> @Sendable (Int) -> Double {
    let progress = recapCountUpProgress(elapsedSeconds: elapsedSeconds, countUpSeconds: countUpSeconds) * 12
    return { month in min(max(progress - Double(month - 1), 0), 1) }
}

/// 地図の 1 つの枠
private struct RecapMapFrameView: View {
    /// 描く枠
    let frame: RecapMapFrame
    /// 枠の大きさ (ポイント)
    let size: CGSize
    /// 月ごとの円の現れ具合 (0〜1)
    let appearance: @Sendable (Int) -> Double

    /// 円のいちばん小さい半径 (枠の短い辺に対する割合)。0.035: 写真の少ない場所の円が、いちばん小さい枠 (共有の画像で短い辺 約 190 ピクセル) でも 6 ピクセルほどの点として見える見当
    private static let minimumMarkRadiusRatio = 0.035
    /// 写真のいちばん多い場所の円の半径 (枠の短い辺に対する割合)。0.075: 写真の量の違いが円の大きさで分かる見当。
    /// 0.11 では国内の見本 (京都・大阪・金沢・鎌倉) の円が重なって本州の形が隠れた (2026-12-12 の CI の画像で見比べた)
    private static let maximumMarkRadiusRatio = 0.075
    /// 枠の角の丸み (枠の短い辺に対する割合)。0.06: ページ 1・3 の四角の角の丸み (モックの 18 / 290) に近い見当
    private static let cornerRadiusRatio = 0.06

    /// 黒い地・陸地・円を重ね、角の丸い枠で切り抜いたもの
    var body: some View {
        let shortSide = min(size.width, size.height)
        ZStack(alignment: .topLeading) {
            RecapColor.ink.color
            frame.land
                .applying(CGAffineTransform(scaleX: size.width, y: size.height))
                // 0.42: 黒い地の上で陸地の形が分かり、円 (黄緑と桃色) より目立たない濃さの見当
                .fill(RecapColor.lavender.color.opacity(0.42), style: FillStyle(eoFill: true))
            ForEach(Array(frame.marks.enumerated()), id: \.offset) { _, mark in
                let scale = appearance(mark.month)
                if scale > 0 {
                    // 半径は写真の量の平方根で増やす (円の面積が写真の量に比例するため)
                    let radius = shortSide * (Self.minimumMarkRadiusRatio + (Self.maximumMarkRadiusRatio - Self.minimumMarkRadiusRatio) * mark.weight.squareRoot()) * scale
                    ZStack {
                        Circle()
                            // 0.3〜0.6: 写真の多い場所ほど濃い、周りのにじみ
                            .fill(RecapColor.pink.color.opacity(0.3 + 0.3 * mark.weight))
                            // 1.5: にじみを円の外へ半径の半分ほど広げる見当。1.7 ではにじみどうしが重なって地図の形が隠れた
                            .frame(width: radius * 2 * 1.5, height: radius * 2 * 1.5)
                        Circle()
                            // 0.75〜1: 写真の多い場所ほど濃い円
                            .fill(RecapColor.lime.color.opacity(0.75 + 0.25 * mark.weight))
                            .frame(width: radius * 2, height: radius * 2)
                    }
                    .position(x: mark.center.x * size.width, y: mark.center.y * size.height)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: shortSide * Self.cornerRadiusRatio))
    }
}
