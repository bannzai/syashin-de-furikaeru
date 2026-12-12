import CoreGraphics
import SwiftUI

/// 最後のページ (ShareSummaryPage) で利用者が選んで共有する、まとめの画像の形。
/// 写真が主役の 8 つの形 (spotlight〜mosaic) と、枚数・行った場所・月ごとの推移の数字を並べる説明的な形 (numbers) がある。
/// どの形にも、1 年のひとことと PCC が書いた賞の名前・講評は入れない (owner の指定。https://github.com/bannzai/syashin-de-furikaeru/issues/88 )
nonisolated enum RecapShareLayout: String, CaseIterable, Identifiable, Sendable {
    /// 1 枚を大きく、その下に 4 枚を小さく (4:5)。最後のページで最初に見せる形 (ShareSummaryPage.firstLayout) のため、点の並びの先頭に置く
    case spotlight
    /// 12 枚の格子 (縦長 4:5)
    case grid
    /// フィルムの帯に 5 枚 (縦長 9:16)
    case film
    /// 撮った月の順に、月の名前を添えた帯で並べる (縦長 9:16)
    case months
    /// 年の数字の形に写真を抜く (4:5)
    case bigYear
    /// 白い縁の写真を斜めに重ねた束 (4:5)
    case printPile
    /// 1 枚を上半分いっぱいに、大きな年と 3 枚を下に (縦長 9:16 のストーリー向け)
    case poster
    /// 大きさの違う枠を組み合わせたモザイク (縦長 4:5)
    case mosaic
    /// 枚数・いちばん撮った月・行った場所・月ごとの推移の数字を、12 枚と一緒に並べる説明的な形 (縦長 9:16。1 年のまとめのページに近い形)
    case numbers

    /// 形を見分ける名前 (rawValue)
    var id: String {
        rawValue
    }

    /// 画像の横と縦の比 (横 : 縦)。SNS で使われる形 (縦長 4:5・ストーリーの 9:16) を混ぜる。
    /// 正方形 1:1 は使わない。最後のページで札の上下に無地の地が大きく空き、寂しく見えたため (owner の指摘「ぽつんとして寂しい」と、Carbon の見た目の再レビューの判定)
    var aspectRatio: CGSize {
        switch self {
        case .grid, .mosaic, .spotlight, .bigYear, .printPile:
            CGSize(width: 4, height: 5)
        case .film, .months, .poster, .numbers:
            CGSize(width: 9, height: 16)
        }
    }

    /// 最後のページで、選んでいる形の下に出す名前
    var name: LocalizedStringResource {
        switch self {
        case .grid:
            // ja: グリッド
            "Grid"
        case .spotlight:
            // ja: 主役の 1 枚
            "Spotlight"
        case .film:
            // ja: フィルム
            "Film"
        case .months:
            // ja: 月めくり
            "Month by month"
        case .bigYear:
            // ja: でっかい年
            "Big year"
        case .printPile:
            // ja: プリントの山
            "Print pile"
        case .poster:
            // ja: ポスター
            "Poster"
        case .mosaic:
            // ja: モザイク
            "Mosaic"
        case .numbers:
            // ja: 数字で振り返る
            "By the numbers"
        }
    }
}

/// layout の形の画像を書き出す大きさ (ピクセル)。横は tuning の書き出す画像の横 (exportPixelWidth。1 ピクセル未満の時は 1) にし、縦は形の比から決める
nonisolated func recapShareImagePixelSize(layout: RecapShareLayout, tuning: RecapTuning) -> (width: Int, height: Int) {
    let width = max(tuning.exportPixelWidth, 1)
    return (width, max(Int((Double(width) * layout.aspectRatio.height / layout.aspectRatio.width).rounded()), 1))
}

/// 共有の画像の形を決めた時の画像の横 (ピクセル)。形の中の位置と大きさは、横がこの値の画像でのピクセルで書き、描く大きさに合わせて掛け直す。
/// 1080: SNS が縦長の画像と正方形の画像に勧める横の大きさで、RecapTuning.standard の書き出す画像の横と同じ
nonisolated let recapShareDesignWidth: CGFloat = 1080

/// 横が recapShareDesignWidth の共有の画像で designPixels ピクセルの長さを、size の大きさで描く時の長さ (ポイント)
nonisolated func recapShareScaled(designPixels: CGFloat, size: CGSize) -> CGFloat {
    designPixels * size.width / recapShareDesignWidth
}

/// layout の形の、page の 12 選と数字を描いたまとめの画像の絵。size は描く大きさ (書き出す画像のピクセルか、最後のページに見せる大きさ) で、layout の比の大きさを渡す。
/// 絵は渡した値 (page の年・枚数・月ごとの枚数・行った場所の数・12 選の写真) だけで決まる
@MainActor func recapShareLayoutView(layout: RecapShareLayout, page: ShareSummaryPage, size: CGSize) -> AnyView {
    AnyView(recapShareLayoutContent(layout: layout, page: page, size: size).frame(width: size.width, height: size.height, alignment: .topLeading).clipped())
}

/// layout の形の絵の中身 (大きさ size で描く。切り抜く前の絵)
@MainActor @ViewBuilder private func recapShareLayoutContent(layout: RecapShareLayout, page: ShareSummaryPage, size: CGSize) -> some View {
    switch layout {
    case .grid:
        gridShareLayout(page: page, size: size)
    case .spotlight:
        spotlightShareLayout(page: page, size: size)
    case .film:
        filmShareLayout(page: page, size: size)
    case .months:
        monthsShareLayout(page: page, size: size)
    case .bigYear:
        bigYearShareLayout(page: page, size: size)
    case .printPile:
        printPileShareLayout(page: page, size: size)
    case .poster:
        posterShareLayout(page: page, size: size)
    case .mosaic:
        mosaicShareLayout(page: page, size: size)
    case .numbers:
        numbersShareLayout(page: page, size: size)
    }
}

/// layout の形の、page のまとめの画像を、recapShareImagePixelSize の大きさの画像にして返す。描けない時は nil
@MainActor func renderRecapShareImage(layout: RecapShareLayout, page: ShareSummaryPage, tuning: RecapTuning) -> CGImage? {
    let pixelSize = recapShareImagePixelSize(layout: layout, tuning: tuning)
    return renderRecapImage(
        content: recapShareLayoutView(layout: layout, page: page, size: CGSize(width: pixelSize.width, height: pixelSize.height)),
        pixelWidth: pixelSize.width,
        pixelHeight: pixelSize.height
    )
}

/// layout の形の、page のまとめの画像を PNG にして directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする
@MainActor func writeRecapShareImage(layout: RecapShareLayout, page: ShareSummaryPage, tuning: RecapTuning, directory: URL, fileName: String) throws -> URL {
    guard let image = renderRecapShareImage(layout: layout, page: page, tuning: tuning) else {
        throw RecapPageImageError.renderFailed
    }
    return try writeRecapPNG(image: image, directory: directory, fileName: fileName)
}

/// 共有の画像の隅に置く、アプリの名前の小さな印 (Zen Kaku Gothic New の Black)。designPixels は横 1080 の画像での文字の大きさ
@MainActor private func recapShareAppMark(color: RecapColor, designPixels: CGFloat, size: CGSize) -> some View {
    // ja: 写真で振り返る
    Text("Photo Recap")
        .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: designPixels, size: size)))
        .foregroundStyle(color.color)
        .lineLimit(1)
        // 0.5: 長い言語でも枠の 1 行に収まるまで縮められる見当
        .minimumScaleFactor(0.5)
}

/// 年の数字 (Unbounded の Black)。枠の幅 widthPixels に収まる大きさで、maximumPixels を超えない (どちらも横 1080 の画像でのピクセル)
@MainActor private func recapShareYear(year: Int, color: RecapColor, maximumPixels: CGFloat, widthPixels: CGFloat, size: CGSize) -> some View {
    RecapBigNumberText(
        text: String(year),
        finalText: String(year),
        maximumSize: recapShareScaled(designPixels: maximumPixels, size: size),
        width: recapShareScaled(designPixels: widthPixels, size: size),
        color: color.color
    )
}

/// 横 1080 の画像での位置と大きさ (ピクセル) を、size の大きさの絵の位置と大きさ (ポイント) にしたもの
nonisolated private func recapShareFrame(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, size: CGSize) -> CGRect {
    CGRect(
        x: recapShareScaled(designPixels: x, size: size),
        y: recapShareScaled(designPixels: y, size: size),
        width: recapShareScaled(designPixels: width, size: size),
        height: recapShareScaled(designPixels: height, size: size)
    )
}

/// 共有の画像の中に置く部品。frame (size の大きさの絵の中のポイント) の位置と大きさに、alignment で寄せて置く
extension View {
    /// self を frame の位置と大きさに置く
    fileprivate func recapSharePlaced(frame: CGRect, alignment: Alignment = .topLeading) -> some View {
        self.frame(width: frame.width, height: frame.height, alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}

/// page の 12 選の index 番目 (0 から) の写真を、frame (size の大きさの絵の中のポイント) に角を cornerRadiusPixels (横 1080 の画像でのピクセル) 丸めて描く。
/// 12 選が index 番目まで無い時と写真を読めなかった時は、モックの写真の場所と同じ色の四角で描く
@MainActor private func recapSharePhoto(page: ShareSummaryPage, index: Int, frame: CGRect, cornerRadiusPixels: CGFloat, size: CGSize) -> some View {
    recapPhotoTile(
        image: page.highlights.indices.contains(index) ? page.photoImages[page.highlights[index].assetLocalIdentifier] : nil,
        placeholderIndex: index,
        // 1: 大きさ 0 の絵でも割らないための下限
        unitFrame: CGRect(x: frame.minX / max(size.width, 1), y: frame.minY / max(size.height, 1), width: frame.width / max(size.width, 1), height: frame.height / max(size.height, 1)),
        size: size,
        cornerRadius: recapShareScaled(designPixels: cornerRadiusPixels, size: size)
    )
}

/// grid の形 (1080 × 1350)。黒い地に、上に年とアプリの名前、その下に 3 列 4 段の 12 枚
@MainActor private func gridShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.ink.color
        recapShareYear(year: page.year, color: .white, maximumPixels: 80, widthPixels: 480, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 40, width: 480, height: 100, size: size), alignment: .leading)
        recapShareAppMark(color: .lime, designPixels: 32, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 552, y: 40, width: 480, height: 100, size: size), alignment: .trailing)
        // 3・4: 12 枚を 3 列 4 段。320: 左右の余白 48 を除いた幅 984 に 12 の隙間で 3 枚。275: 上の 164 と下の余白 50 を除いた高さに 12 の隙間で 4 段。12: 写真どうしが別の写真に見える隙間
        ForEach(0..<12, id: \.self) { index in
            recapSharePhoto(
                page: page,
                index: index,
                frame: recapShareFrame(x: 48 + CGFloat(index % 3) * (320 + 12), y: 164 + CGFloat(index / 3) * (275 + 12), width: 320, height: 275, size: size),
                cornerRadiusPixels: 18,
                size: size
            )
        }
    }
}

/// spotlight の形 (1080 × 1350)。白い地に、1 枚目を大きく、その下に 2〜5 枚目を小さく並べ、下に年とアプリの名前
@MainActor private func spotlightShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.white.color
        recapSharePhoto(page: page, index: 0, frame: recapShareFrame(x: 40, y: 40, width: 1000, height: 840, size: size), cornerRadiusPixels: 36, size: size)
        // 4: 小さい写真の列の枚数。238: 1000 の幅に 16 の隙間で 4 枚を並べた 1 辺
        ForEach(1..<5, id: \.self) { index in
            recapSharePhoto(
                page: page,
                index: index,
                frame: recapShareFrame(x: 40 + CGFloat(index - 1) * (238 + 16), y: 904, width: 238, height: 238, size: size),
                cornerRadiusPixels: 20,
                size: size
            )
        }
        recapShareYear(year: page.year, color: .ink, maximumPixels: 150, widthPixels: 640, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 40, y: 1166, width: 640, height: 150, size: size), alignment: .bottomLeading)
        recapShareAppMark(color: .ink, designPixels: 32, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 700, y: 1166, width: 340, height: 150, size: size), alignment: .bottomTrailing)
    }
}

/// film の形 (1080 × 1920)。橙の地に、上に年、まん中に黒いフィルムの帯 (両脇に送り穴) と 1〜5 枚目の駒、下にアプリの名前
@MainActor private func filmShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.orange.color
        recapShareYear(year: page.year, color: .ink, maximumPixels: 120, widthPixels: 920, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 80, y: 70, width: 920, height: 130, size: size), alignment: .leading)
        RecapColor.ink.color
            .recapSharePlaced(frame: recapShareFrame(x: 150, y: 240, width: 780, height: 1560, size: size))
        // 送り穴: 帯の左右の端から 22 の所に、80 ごとに 28 × 40 の穴。19: 帯の高さ 1560 に入る数
        ForEach(0..<19, id: \.self) { row in
            ForEach([172, 880] as [CGFloat], id: \.self) { x in
                RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 6, size: size))
                    .fill(RecapColor.orange.color)
                    .recapSharePlaced(frame: recapShareFrame(x: x, y: 270 + CGFloat(row) * 80, width: 28, height: 40, size: size))
            }
        }
        // 5: 帯に入る駒の数。260・32: 駒の高さと駒の間
        ForEach(0..<5, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 230, y: 290 + CGFloat(index) * (260 + 32), width: 620, height: 260, size: size), cornerRadiusPixels: 6, size: size)
        }
        recapShareAppMark(color: .ink, designPixels: 32, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 80, y: 1820, width: 920, height: 70, size: size), alignment: .leading)
    }
}

/// months の形 (1080 × 1920)。白い地に、上に年、その下に 12 選 (12 枚まで) を撮った日時の順に、撮った月の名前を添えた横長の帯で並べる。12 選が 0 枚の時は帯の場所を写真の代わりの色で埋める
@MainActor private func monthsShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    let ordered = Array(page.highlights.enumerated().sorted { $0.element.capturedAt < $1.element.capturedAt }.prefix(12))
    // 1600: 帯を並べる高さ (240 から 1840 まで)。10: 帯の間
    let bandHeight = (1600 - 10 * CGFloat(max(ordered.count - 1, 0))) / CGFloat(max(ordered.count, 1))
    return ZStack(alignment: .topLeading) {
        RecapColor.white.color
        recapShareYear(year: page.year, color: .ink, maximumPixels: 130, widthPixels: 984, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 60, width: 984, height: 150, size: size), alignment: .leading)
        ForEach(Array(ordered.enumerated()), id: \.offset) { row, item in
            let y = 240 + CGFloat(row) * (bandHeight + 10)
            Text(verbatim: recapCalendar.shortMonthSymbols[recapCalendar.component(.month, from: item.element.capturedAt) - 1])
                // 44: 帯の左の 170 の幅に、英語の省略形 (Sep) も 1 行で入る大きさ
                .font(RecapFont.unboundedBlack.font(size: recapShareScaled(designPixels: min(44, bandHeight * 0.6), size: size)))
                .foregroundStyle(RecapColor.ink.color)
                .lineLimit(1)
                // 0.4: 長い月の名前も帯の左に収める
                .minimumScaleFactor(0.4)
                .recapSharePlaced(frame: recapShareFrame(x: 48, y: y, width: 170, height: bandHeight, size: size), alignment: .leading)
            recapSharePhoto(page: page, index: item.offset, frame: recapShareFrame(x: 230, y: y, width: 802, height: bandHeight, size: size), cornerRadiusPixels: 14, size: size)
        }
        // 12 選が 0 枚の時も、ほかの形が写真の代わりの色の枠を出すのと同じに、帯を並べる場所を代わりの色で埋め、年の文字だけの白い画像にしない
        if ordered.isEmpty {
            recapSharePhoto(page: page, index: 0, frame: recapShareFrame(x: 48, y: 240, width: 984, height: 1600, size: size), cornerRadiusPixels: 14, size: size)
        }
        recapShareAppMark(color: .ink, designPixels: 28, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1852, width: 984, height: 50, size: size), alignment: .trailing)
    }
}

/// bigYear の形 (1080 × 1350)。黄緑の地に、年の数字を上下 2 段の大きな文字にし、文字の形に 12 選の写真を抜く。下にアプリの名前
@MainActor private func bigYearShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    let yearText = String(page.year)
    let lines = [String(yearText.prefix(yearText.count / 2)), String(yearText.suffix(yearText.count - yearText.count / 2))]
    // 540: 2 段の文字の 1 段の高さ。1000: 左右の余白 40 を除いた幅
    let fontSize = lines.map { recapFittingFontSize(text: $0, font: .unboundedBlack, maximumSize: recapShareScaled(designPixels: 640, size: size), kerningRatio: recapBigNumberKerningRatio, width: recapShareScaled(designPixels: 1000, size: size)) }.min() ?? 0
    return ZStack(alignment: .topLeading) {
        RecapColor.lime.color
        // 3 列 4 段: 文字の形の中に、どの段にも写真が入る並び
        ZStack(alignment: .topLeading) {
            ForEach(0..<12, id: \.self) { index in
                recapSharePhoto(
                    page: page,
                    index: index,
                    frame: recapShareFrame(x: 40 + CGFloat(index % 3) * 334, y: 40 + CGFloat(index / 3) * 270, width: 334, height: 270, size: size),
                    cornerRadiusPixels: 0,
                    size: size
                )
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(lines.enumerated()), id: \.offset) { row, line in
                    Text(verbatim: line)
                        .font(RecapFont.unboundedBlack.font(size: fontSize))
                        .kerning(fontSize * recapBigNumberKerningRatio)
                        .lineLimit(1)
                        .fixedSize()
                        .recapSharePlaced(frame: recapShareFrame(x: 40, y: 40 + CGFloat(row) * 540, width: 1000, height: 540, size: size), alignment: .center)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        recapShareAppMark(color: .ink, designPixels: 40, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 40, y: 1180, width: 1000, height: 120, size: size), alignment: .leading)
    }
}

/// printPile の形で、白い縁の写真を置く位置 (横 1080 の画像での中心のピクセル) と傾き (度)。下に重なるものから順に並べ、最後が 1 枚目 (いちばん上)
nonisolated private let printPilePlacements: [(photoIndex: Int, center: CGPoint, rotationDegrees: Double)] = [
    (5, CGPoint(x: 320, y: 400), -12),
    (4, CGPoint(x: 760, y: 390), 10),
    (3, CGPoint(x: 330, y: 820), 8),
    (2, CGPoint(x: 750, y: 830), -9),
    (1, CGPoint(x: 540, y: 560), -5),
    (0, CGPoint(x: 540, y: 700), 4),
]

/// printPile の形 (1080 × 1350)。青い地に、白い縁を付けた 1〜6 枚目を斜めに重ねた束、下に年とアプリの名前。
/// 傾きは Canvas の回転で付ける。rotationEffect は画像の書き出し (ImageRenderer) で描き終わるのを待ちきれず、真っ黒な画像になったため (RecapFrameView の板の傾きと同じ事情)
@MainActor private func printPileShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.blue.color
        Canvas { context, _ in
            for placement in printPilePlacements {
                var printContext = context
                printContext.translateBy(x: recapShareScaled(designPixels: placement.center.x, size: size), y: recapShareScaled(designPixels: placement.center.y, size: size))
                printContext.rotate(by: .degrees(placement.rotationDegrees))
                // 520 × 620: 白い縁の大きさ (中心から左右に 260・上下に 310)。24: 縁の幅。472: 写真の 1 辺 (下の縁を広くしたプリントの形)。10・4: 縁と写真の角の丸み
                printContext.fill(
                    Path(roundedRect: recapShareFrame(x: -260, y: -310, width: 520, height: 620, size: size), cornerRadius: recapShareScaled(designPixels: 10, size: size)),
                    with: .color(RecapColor.white.color)
                )
                let photoFrame = recapShareFrame(x: -236, y: -286, width: 472, height: 472, size: size)
                printContext.clip(to: Path(roundedRect: photoFrame, cornerRadius: recapShareScaled(designPixels: 4, size: size)))
                if let image = page.highlights.indices.contains(placement.photoIndex) ? page.photoImages[page.highlights[placement.photoIndex].assetLocalIdentifier].flatMap({ recapCenterCroppedImage(image: $0, aspectRatio: 1) }) : nil {
                    printContext.draw(Image(decorative: image, scale: 1), in: photoFrame)
                } else {
                    printContext.fill(Path(photoFrame), with: .color(RecapColor.photoPlaceholders[placement.photoIndex % RecapColor.photoPlaceholders.count].color))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        recapShareYear(year: page.year, color: .white, maximumPixels: 130, widthPixels: 640, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1170, width: 640, height: 140, size: size), alignment: .bottomLeading)
        recapShareAppMark(color: .white, designPixels: 32, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 700, y: 1170, width: 332, height: 140, size: size), alignment: .bottomTrailing)
    }
}

/// image のまん中を、横 : 縦が aspectRatio : 1 になるように切り抜いた画像。切り抜けない時は nil
nonisolated func recapCenterCroppedImage(image: CGImage, aspectRatio: CGFloat) -> CGImage? {
    let imageWidth = CGFloat(image.width)
    let imageHeight = CGFloat(image.height)
    // 1・0.0001: 高さ 0 の画像と 0 以下の比を渡された時に 0 で割らないための下限
    let cropSize = imageWidth / max(imageHeight, 1) > aspectRatio ? CGSize(width: imageHeight * aspectRatio, height: imageHeight) : CGSize(width: imageWidth, height: imageWidth / max(aspectRatio, 0.0001))
    return image.cropping(to: CGRect(x: ((imageWidth - cropSize.width) / 2).rounded(.down), y: ((imageHeight - cropSize.height) / 2).rounded(.down), width: cropSize.width.rounded(.down), height: cropSize.height.rounded(.down)))
}

/// poster の形 (1080 × 1920)。橙の地に、1 枚目を上半分いっぱいに置き、その下に大きな年、2〜4 枚目の 3 枚、アプリの名前
@MainActor private func posterShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.orange.color
        recapSharePhoto(page: page, index: 0, frame: recapShareFrame(x: 0, y: 0, width: 1080, height: 1180, size: size), cornerRadiusPixels: 0, size: size)
        recapShareYear(year: page.year, color: .ink, maximumPixels: 300, widthPixels: 984, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1210, width: 984, height: 300, size: size), alignment: .leading)
        // 3: 下の列の枚数。317: 984 の幅に 16 の隙間で 3 枚を並べた幅
        ForEach(1..<4, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 48 + CGFloat(index - 1) * (317 + 16), y: 1540, width: 317, height: 240, size: size), cornerRadiusPixels: 18, size: size)
        }
        recapShareAppMark(color: .ink, designPixels: 32, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1808, width: 984, height: 70, size: size), alignment: .leading)
    }
}

/// mosaic の形で、写真を置く枠 (4 列 5 段の格子の、列・段・幅・高さのマス目) と、そこに置く 12 選の番号。番号が nil の枠には年とアプリの名前を置く
nonisolated private let mosaicCells: [(column: Int, row: Int, columnSpan: Int, rowSpan: Int, photoIndex: Int?)] = [
    (0, 0, 2, 2, 0),
    (2, 0, 1, 1, 1),
    (3, 0, 1, 1, nil),
    (2, 1, 2, 1, 2),
    (0, 2, 1, 2, 3),
    (1, 2, 1, 1, 4),
    (1, 3, 1, 1, 5),
    (2, 2, 2, 2, 6),
    (0, 4, 1, 1, 7),
    (1, 4, 2, 1, 8),
    (3, 4, 1, 1, 9),
]

/// mosaic の形 (1080 × 1350)。桃色の地に、4 列 5 段のマスを組み合わせた大きさの違う 10 の枠の写真と、黄緑の枠の年とアプリの名前
@MainActor private func mosaicShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    // 245: 1016 の幅 (左右の余白 32 を除いた幅) に 12 の隙間で 4 マスを並べた 1 辺。38: 5 段 (1273) を高さ 1350 の上下のまん中に置く上の余白
    let cellFrame = { (cell: (column: Int, row: Int, columnSpan: Int, rowSpan: Int, photoIndex: Int?)) in
        recapShareFrame(
            x: 32 + CGFloat(cell.column) * (245 + 12),
            y: 38 + CGFloat(cell.row) * (245 + 12),
            width: CGFloat(cell.columnSpan) * 245 + CGFloat(cell.columnSpan - 1) * 12,
            height: CGFloat(cell.rowSpan) * 245 + CGFloat(cell.rowSpan - 1) * 12,
            size: size
        )
    }
    return ZStack(alignment: .topLeading) {
        RecapColor.pink.color
        ForEach(Array(mosaicCells.enumerated()), id: \.offset) { _, cell in
            if let photoIndex = cell.photoIndex {
                recapSharePhoto(page: page, index: photoIndex, frame: cellFrame(cell), cornerRadiusPixels: 24, size: size)
            } else {
                // 24: 年とアプリの名前を枠の縁から離す余白
                VStack(alignment: .leading, spacing: 0) {
                    recapShareAppMark(color: .ink, designPixels: 26, size: size)
                    Spacer(minLength: 0)
                    recapShareYear(year: page.year, color: .ink, maximumPixels: 90, widthPixels: 197, size: size)
                }
                .padding(recapShareScaled(designPixels: 24, size: size))
                .frame(width: cellFrame(cell).width, height: cellFrame(cell).height, alignment: .topLeading)
                .background(RecapColor.lime.color, in: RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 24, size: size)))
                .offset(x: cellFrame(cell).minX, y: cellFrame(cell).minY)
            }
        }
    }
}

/// numbers の形の「場所」の札に書く値。地名を付けた場所が 1 つも無い時 (位置の付いた写真が無い時と、地名を得られなかった時) は、行った場所が 0 か所だと読めないよう "-" にする
/// ("-": いちばん撮った月が無い時の札と同じ記号)
nonisolated func recapSharePlaceCountText(placeCount: Int) -> String {
    placeCount > 0 ? placeCount.formatted() : "-"
}

/// numbers の形 (1080 × 1920)。1 年のまとめのページに近い説明的な形。黒い地の台に、見出し・12 選の 4 列 3 段・撮った写真の枚数・いちばん撮った月・行った場所の数・12 選の枚数の札と、
/// 月ごとの枚数の棒を並べる
@MainActor private func numbersShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    let topMonth = busiestMonth(monthlyCounts: page.monthlyCounts)
    let maximumCount = max(page.monthlyCounts.max() ?? 0, 1)
    return ZStack(alignment: .topLeading) {
        RecapColor.ink.color
        RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 56, size: size))
            .fill(RecapColor.card.color)
            .recapSharePlaced(frame: recapShareFrame(x: 40, y: 40, width: 1000, height: 1840, size: size))
        // ja: わたしの %@
        Text("My \(String(page.year))")
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 84, size: size)))
            .foregroundStyle(RecapColor.white.color)
            .lineLimit(1)
            // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
            .minimumScaleFactor(0.6)
            .recapSharePlaced(frame: recapShareFrame(x: 88, y: 90, width: 904, height: 120, size: size), alignment: .leading)
        // 4 列 3 段。215: 904 の幅に 14 の隙間で 4 枚を並べた 1 辺
        ForEach(0..<12, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 88 + CGFloat(index % 4) * (215 + 14), y: 236 + CGFloat(index / 4) * (215 + 14), width: 215, height: 215, size: size), cornerRadiusPixels: 20, size: size)
        }
        // ja: 撮った写真
        numbersTile(title: Text("Photos taken"), value: Text(verbatim: page.photoCount.formatted()), valueFont: .unboundedBlack, color: .lavender, frame: recapShareFrame(x: 88, y: 944, width: 444, height: 190, size: size), size: size)
        numbersTile(
            // ja: いちばん撮った月
            title: Text("Top month"),
            // "-": どの月も 0 枚で、いちばん撮った月が無いことを、札の形を崩さずに示す記号 (1 年のまとめのページと同じ)
            value: Text(verbatim: topMonth.map { recapCalendar.standaloneMonthSymbols[$0 - 1] } ?? "-"),
            valueFont: .zenKakuGothicNewBlack,
            color: .lime,
            frame: recapShareFrame(x: 548, y: 944, width: 444, height: 190, size: size),
            size: size
        )
        // ja: 場所
        numbersTile(title: Text("Places"), value: Text(verbatim: recapSharePlaceCountText(placeCount: page.placeCount)), valueFont: .unboundedBlack, color: .yellow, frame: recapShareFrame(x: 88, y: 1150, width: 444, height: 190, size: size), size: size)
        // ja: 12 選
        numbersTile(title: Text("Top picks"), value: Text(verbatim: page.highlights.count.formatted()), valueFont: .unboundedBlack, color: .teal, frame: recapShareFrame(x: 548, y: 1150, width: 444, height: 190, size: size), size: size)
        // 月ごとの枚数の棒。いちばん撮った月の棒を桃色にする (月ごとの枚数のページと同じ強調)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 28, size: size))
                .fill(RecapColor.white.color)
            // ja: 月ごと
            Text("By month")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 30, size: size)))
                .foregroundStyle(RecapColor.ink.color)
                .recapSharePlaced(frame: recapShareFrame(x: 28, y: 20, width: 848, height: 50, size: size), alignment: .leading)
            // 12: 月の数。60: 棒の幅。最初と最後の棒を台の内側の幅 848 の両端にそろえ、12 本を等しい間隔で並べる
            ForEach(Array(page.monthlyCounts.prefix(12).enumerated()), id: \.offset) { month, count in
                let barHeight = 300 * CGFloat(count) / CGFloat(maximumCount)
                RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 8, size: size))
                    .fill((topMonth == month + 1 ? RecapColor.pink : RecapColor.ink).color)
                    .recapSharePlaced(frame: recapShareFrame(x: 28 + CGFloat(month) * (848 - 60) / 11, y: 90 + 300 - barHeight, width: 60, height: max(barHeight, 4), size: size))
            }
        }
        .recapSharePlaced(frame: recapShareFrame(x: 88, y: 1360, width: 904, height: 420, size: size))
        recapShareAppMark(color: .lavender, designPixels: 30, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 88, y: 1796, width: 904, height: 60, size: size), alignment: .trailing)
    }
}

/// numbers の形の札。title (札の名前) と value (値。valueFont の書体) を color の札に載せ、frame (size の大きさの絵の中のポイント) に置く
@MainActor private func numbersTile(title: Text, value: Text, valueFont: RecapFont, color: RecapColor, frame: CGRect, size: CGSize) -> some View {
    // 8: 札の名前と値の間
    VStack(alignment: .leading, spacing: recapShareScaled(designPixels: 8, size: size)) {
        title
            // 30: 札の名前の大きさ
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 30, size: size)))
            .lineLimit(1)
            // 0.5: 長い言語でも札の 1 行に収まるまで縮められる見当
            .minimumScaleFactor(0.5)
        value
            // 72: 札の値として目立つ大きさ
            .font(valueFont.font(size: recapShareScaled(designPixels: 72, size: size)))
            .lineLimit(1)
            // 0.3: 長い月の名前・6 桁の枚数でも 1 行に収まるまで縮められる見当
            .minimumScaleFactor(0.3)
    }
    .foregroundStyle(RecapColor.ink.color)
    // 28: 札の内側の余白
    .padding(recapShareScaled(designPixels: 28, size: size))
    .frame(width: frame.width, height: frame.height, alignment: .topLeading)
    .background(color.color, in: RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 28, size: size)))
    .offset(x: frame.minX, y: frame.minY)
}
