import CoreGraphics
import SwiftUI

/// 最後のページ (ShareSummaryPage) で利用者が選んで共有する、まとめの画像の形。
/// 写真が主役の 8 つの形 (spotlight〜mosaic) と、枚数・月ごとの推移 (選んだ時は行った場所も) の数字を並べる説明的な形 (numbers) がある。
/// どの形にも、1 年のひとことと PCC が書いた賞の名前・講評は入れない (owner の指定。https://github.com/bannzai/syashin-de-furikaeru/issues/88 )
nonisolated enum RecapShareLayout: String, CaseIterable, Identifiable, Sendable {
    /// 1 枚を大きく、その下に 4 枚を小さく (4:5)。最後のページで最初に見せる形 (ShareSummaryPage.firstLayout) のため、点の並びの先頭に置く
    case spotlight
    /// 12 枚の格子 (縦長 4:5)
    case grid
    /// フィルムの帯に 4 枚 (縦長 9:16)
    case film
    /// 撮った月の順に、月の名前の札を載せた写真を 2 列に並べる (縦長 9:16)
    case months
    /// 画像いっぱいの年の数字の形に、1 文字に 1 枚ずつ写真を抜く (4:5)
    case bigYear
    /// 白い縁の写真を斜めに重ねた束 (4:5)
    case printPile
    /// 1 枚を上半分いっぱいに、大きな年と 3 枚を下に (縦長 9:16 のストーリー向け)
    case poster
    /// 大きさの違う枠を組み合わせたモザイク (縦長 4:5)
    case mosaic
    /// 枚数・いちばん撮った月・月ごとの推移 (共有するものに場所と人を入れる時は行った場所も) の数字を、12 枚と一緒に並べる説明的な形 (縦長 9:16。1 年のまとめのページに近い形)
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
/// 絵は渡した値 (page の年・枚数・月ごとの枚数・行った場所の数・12 選の写真と、行った場所を入れるか includesPlacesAndPeople) だけで決まる。
/// includesPlacesAndPeople が false の時は、行った場所の数を描かない (利用者が最後のページで入れると選んだ時だけ描く。owner の決定。issue #133)
@MainActor func recapShareLayoutView(layout: RecapShareLayout, page: ShareSummaryPage, includesPlacesAndPeople: Bool, size: CGSize) -> AnyView {
    AnyView(recapShareLayoutContent(layout: layout, page: page, includesPlacesAndPeople: includesPlacesAndPeople, size: size).frame(width: size.width, height: size.height, alignment: .topLeading).clipped())
}

/// layout の形の絵の中身 (大きさ size で描く。切り抜く前の絵)
@MainActor @ViewBuilder private func recapShareLayoutContent(layout: RecapShareLayout, page: ShareSummaryPage, includesPlacesAndPeople: Bool, size: CGSize) -> some View {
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
        numbersShareLayout(page: page, includesPlacesAndPeople: includesPlacesAndPeople, size: size)
    }
}

/// layout の形の、page のまとめの画像 (行った場所を入れるかは includesPlacesAndPeople) を、recapShareImagePixelSize の大きさの画像にして返す。描けない時は nil
@MainActor func renderRecapShareImage(layout: RecapShareLayout, page: ShareSummaryPage, includesPlacesAndPeople: Bool, tuning: RecapTuning) -> CGImage? {
    let pixelSize = recapShareImagePixelSize(layout: layout, tuning: tuning)
    return renderRecapImage(
        content: recapShareLayoutView(layout: layout, page: page, includesPlacesAndPeople: includesPlacesAndPeople, size: CGSize(width: pixelSize.width, height: pixelSize.height)),
        pixelWidth: pixelSize.width,
        pixelHeight: pixelSize.height
    )
}

/// layout の形の、page のまとめの画像 (行った場所を入れるかは includesPlacesAndPeople) を PNG にして directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする
@MainActor func writeRecapShareImage(layout: RecapShareLayout, page: ShareSummaryPage, includesPlacesAndPeople: Bool, tuning: RecapTuning, directory: URL, fileName: String) throws -> URL {
    guard let image = renderRecapShareImage(layout: layout, page: page, includesPlacesAndPeople: includesPlacesAndPeople, tuning: tuning) else {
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

/// film の形 (1080 × 1920)。黄の地に、上に年とアプリの名前、その下に画像の下の端まで続く黒いフィルムの帯 (両脇に送り穴) と 1〜4 枚目の駒。
/// 地は最後のページの橙と分かれる色にする (橙の地では札がページに溶け、寂しく見えたため。Carbon の見た目のレビューの指摘。poster・months の地も同じ)
@MainActor private func filmShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.yellow.color
        // 130・560: 帯の上の 1 行に年とアプリの名前を左右に並べて、どちらも縮まない高さと幅の見当。36: 最後のページの札 (画像の約 3.7 分の 1) でも名前を読める大きさ
        recapShareYear(year: page.year, color: .ink, maximumPixels: 130, widthPixels: 560, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 75, y: 44, width: 560, height: 130, size: size), alignment: .leading)
        recapShareAppMark(color: .ink, designPixels: 36, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 655, y: 44, width: 350, height: 130, size: size), alignment: .trailing)
        // 930: 画像の幅の 86%。帯の左右に地の色が見えて、フィルムの形だと分かる太さ。1714: 206 から画像の下の端まで
        RecapColor.ink.color
            .recapSharePlaced(frame: recapShareFrame(x: 75, y: 206, width: 930, height: 1714, size: size))
        // 送り穴: 帯の左右の端から 24 の所に、82 ごとに 32 × 44 の穴。32: 帯の端と駒の間 (80) に、左右 24 の黒を残して入る幅。44・82: 縦長の穴と穴の間がほぼ同じ長さになり、フィルムの送り穴に見える高さと間隔。21: 帯の高さ 1714 に入る数。7: 角を丸めても四角い穴に見える丸み
        ForEach(0..<21, id: \.self) { row in
            ForEach([99, 949] as [CGFloat], id: \.self) { x in
                RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 7, size: size))
                    .fill(RecapColor.yellow.color)
                    .recapSharePlaced(frame: recapShareFrame(x: x, y: 225 + CGFloat(row) * 82, width: 32, height: 44, size: size))
            }
        }
        // 4: 帯に入る駒の数。5 枚では駒が幅の 4 割の高さしか無く、写真の上下 (猫の耳・器の縁) が切れた。395・22: 230 から帯の下の端の手前まで 4 枚を並べた駒の高さと駒の間。10: 四角い駒に見えるよう、ほかの形の写真 (18〜24) より小さくした丸み
        ForEach(0..<4, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 155, y: 230 + CGFloat(index) * (395 + 22), width: 770, height: 395, size: size), cornerRadiusPixels: 10, size: size)
        }
    }
}

/// months の形で、count 枚の写真を置く枠 (横 1080 の画像でのピクセル)。count 個を、左上から右へ、次の段へと並べた順に返す。
/// 4 枚以上は 2 列に並べ、奇数の時は最後の 1 枚を 2 列分の幅にする (右下に地の色だけの空きを作らないため)。3 枚以下は 1 列にする (2 列では写真が 2 段だけの細い縦長になるため)
nonisolated func monthsShareTileFrames(count: Int) -> [CGRect] {
    let columnCount = count > 3 ? 2 : 1
    let rowCount = (max(count, 1) + columnCount - 1) / columnCount
    // 984: 左右の余白 48 を除いた幅。1672: 上の年の下 (200) から、下の余白 48 の上までの高さ。16: 写真どうしが別の写真に見える隙間
    let tileWidth = (984 - 16 * CGFloat(columnCount - 1)) / CGFloat(columnCount)
    let tileHeight = (1672 - 16 * CGFloat(rowCount - 1)) / CGFloat(rowCount)
    return (0..<max(count, 0)).map { index in
        CGRect(
            x: 48 + CGFloat(index % columnCount) * (tileWidth + 16),
            y: 200 + CGFloat(index / columnCount) * (tileHeight + 16),
            width: index == count - 1 && index % columnCount == 0 ? 984 : tileWidth,
            height: tileHeight
        )
    }
}

/// months の形 (1080 × 1920)。薄紫の地に、上に年とアプリの名前、その下に 12 選 (12 枚まで) を撮った日時の順に 2 列で並べ、写真の左上の角に撮った月の名前の札を載せる。12 選が 0 枚の時は写真の場所を写真の代わりの色で埋める
@MainActor private func monthsShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    let ordered = Array(page.highlights.enumerated().sorted { $0.element.capturedAt < $1.element.capturedAt }.prefix(12))
    return ZStack(alignment: .topLeading) {
        RecapColor.lavender.color
        // 130・600・36: フィルムの形の上の行と同じ高さと名前の大きさで、左右の余白が狭い分だけ年の幅を広げる
        recapShareYear(year: page.year, color: .ink, maximumPixels: 130, widthPixels: 600, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 44, width: 600, height: 130, size: size), alignment: .leading)
        recapShareAppMark(color: .ink, designPixels: 36, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 682, y: 44, width: 350, height: 130, size: size), alignment: .trailing)
        // 24: 大きさの違う写真を敷き詰める mosaic の形と同じ丸み
        ForEach(Array(zip(ordered, monthsShareTileFrames(count: ordered.count)).enumerated()), id: \.offset) { _, tile in
            recapSharePhoto(page: page, index: tile.0.offset, frame: recapShareFrame(x: tile.1.minX, y: tile.1.minY, width: tile.1.width, height: tile.1.height, size: size), cornerRadiusPixels: 24, size: size)
            Text(verbatim: recapCalendar.shortMonthSymbols[recapCalendar.component(.month, from: tile.0.element.capturedAt) - 1])
                // 40: 最後のページの札 (画像の約 3.7 分の 1) でも月を読める大きさ
                .font(RecapFont.unboundedBlack.font(size: recapShareScaled(designPixels: 40, size: size)))
                .foregroundStyle(RecapColor.ink.color)
                .lineLimit(1)
                // 0.4: 長い月の名前も写真の幅に収める
                .minimumScaleFactor(0.4)
                // 22・8: 札の中の文字の左右と上下の余白
                .padding(.horizontal, recapShareScaled(designPixels: 22, size: size))
                .padding(.vertical, recapShareScaled(designPixels: 8, size: size))
                .background(RecapColor.white.color, in: Capsule())
                // 16: 札を写真の角の丸みの内側に置く余白
                .recapSharePlaced(frame: recapShareFrame(x: tile.1.minX + 16, y: tile.1.minY + 16, width: tile.1.width - 32, height: tile.1.height - 32, size: size))
        }
        // 12 選が 0 枚の時も、ほかの形が写真の代わりの色の枠を出すのと同じに、写真を並べる場所を代わりの色で埋め、年の文字だけの画像にしない
        if ordered.isEmpty {
            ForEach(monthsShareTileFrames(count: 1), id: \.minY) { tileFrame in
                recapSharePhoto(page: page, index: 0, frame: recapShareFrame(x: tileFrame.minX, y: tileFrame.minY, width: tileFrame.width, height: tileFrame.height, size: size), cornerRadiusPixels: 24, size: size)
            }
        }
    }
}

/// bigYear の形 (1080 × 1350)。黄緑の地に、年の数字を上下 2 段で画像いっぱいの大きさに伸ばし、1 文字に 1 枚ずつ写真を抜く。下にアプリの名前
@MainActor private func bigYearShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    let yearText = String(page.year)
    let lines = [String(yearText.prefix(yearText.count / 2)), String(yearText.suffix(yearText.count - yearText.count / 2))]
    return ZStack(alignment: .topLeading) {
        RecapColor.lime.color
        ForEach(Array(lines.enumerated()), id: \.offset) { row, line in
            // 1016・24: 左右の余白 32 を除いた幅と、文字の間。586: 上の余白 32 と、アプリの名前の行 (名前の上下に余白が見える高さ 122) を除いた高さに、24 の間で 2 段
            let glyphWidth = (1016 - 24 * CGFloat(max(line.count - 1, 0))) / CGFloat(max(line.count, 1))
            ForEach(Array(line.enumerated()), id: \.offset) { column, character in
                let frame = recapShareFrame(x: 32 + CGFloat(column) * (glyphWidth + 24), y: 32 + CGFloat(row) * (586 + 24), width: glyphWidth, height: 586, size: size)
                recapSharePhoto(page: page, index: row * lines[0].count + column, frame: frame, cornerRadiusPixels: 0, size: size)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    // 24: 0 と 6 の穴が写真のまん中 (顔) を大きく抜かず、6 の穴と右の切れ目がつぶれない太さの見当
                    .clipShape(recapGlyphPath(character: character, font: .unboundedBlack, frame: frame, thickening: recapShareScaled(designPixels: 24, size: size)))
            }
        }
        // 45: すぐ上の 2 の底の左の端 (字の枠の左の端より 13 内側) にそろえる
        recapShareAppMark(color: .ink, designPixels: 40, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 45, y: 1250, width: 1003, height: 72, size: size), alignment: .leading)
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

/// poster の形 (1080 × 1920)。黒い地に、1 枚目を上半分いっぱいに置き、その下に大きな年、2〜4 枚目の 3 枚、アプリの名前
@MainActor private func posterShareLayout(page: ShareSummaryPage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
        RecapColor.ink.color
        recapSharePhoto(page: page, index: 0, frame: recapShareFrame(x: 0, y: 0, width: 1080, height: 1180, size: size), cornerRadiusPixels: 0, size: size)
        recapShareYear(year: page.year, color: .lime, maximumPixels: 300, widthPixels: 984, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1210, width: 984, height: 300, size: size), alignment: .leading)
        // 3: 下の列の枚数。317: 984 の幅に 16 の隙間で 3 枚を並べた幅
        ForEach(1..<4, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 48 + CGFloat(index - 1) * (317 + 16), y: 1540, width: 317, height: 240, size: size), cornerRadiusPixels: 18, size: size)
        }
        // 36: ほかの縦長の形 (film・months) のアプリの名前と同じ大きさ
        recapShareAppMark(color: .white, designPixels: 36, size: size)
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

/// numbers の形の、2 段に並べる札の種類
nonisolated enum RecapShareNumbersTile: Hashable, Sendable {
    /// 撮った写真の枚数
    case photoCount
    /// いちばん撮った月
    case topMonth
    /// 行った場所の数
    case placeCount
    /// 12 選の枚数
    case highlightCount
}

/// numbers の形の札と、それぞれを置く場所 (1080 × 1920 の画像のピクセル)。上の段に撮った写真の枚数といちばん撮った月を並べる。
/// includesPlacesAndPeople が true の時は下の段に行った場所の数と 12 選の枚数を並べ、false の時は行った場所の数の札を置かず、12 選の枚数の札を下の段の幅いっぱいに広げる
/// (札の跡を空けたままにすると、何かを消した跡に見えるため)
nonisolated func recapShareNumbersTileFrames(includesPlacesAndPeople: Bool) -> [(tile: RecapShareNumbersTile, frame: CGRect)] {
    // 48・548: 左右の余白 48 と、984 の幅を 16 の隙間で 2 つに分けた札 (幅 484) の左の端。922・1146: 12 選の 3 段の下と、上の段の札 (高さ 208) の下に 16 を空けた上の端
    let upperRow: [(tile: RecapShareNumbersTile, frame: CGRect)] = [
        (.photoCount, CGRect(x: 48, y: 922, width: 484, height: 208)),
        (.topMonth, CGRect(x: 548, y: 922, width: 484, height: 208)),
    ]
    guard includesPlacesAndPeople else {
        return upperRow + [(.highlightCount, CGRect(x: 48, y: 1146, width: 984, height: 208))]
    }
    return upperRow + [
        (.placeCount, CGRect(x: 48, y: 1146, width: 484, height: 208)),
        (.highlightCount, CGRect(x: 548, y: 1146, width: 484, height: 208)),
    ]
}

/// numbers の形 (1080 × 1920)。1 年のまとめのページに近い説明的な形。黒い地に、見出し・12 選の 4 列 3 段・撮った写真の枚数・いちばん撮った月・12 選の枚数の札
/// (includesPlacesAndPeople が true の時は行った場所の数の札も。並べ方は recapShareNumbersTileFrames) と、月ごとの枚数の棒を並べる
@MainActor private func numbersShareLayout(page: ShareSummaryPage, includesPlacesAndPeople: Bool, size: CGSize) -> some View {
    let topMonth = busiestMonth(monthlyCounts: page.monthlyCounts)
    let maximumCount = max(page.monthlyCounts.max() ?? 0, 1)
    return ZStack(alignment: .topLeading) {
        RecapColor.ink.color
        // この形の文字と写真は、外側の板があった時の大きさの約 1.1 倍にする。板を無くして中身の幅が 904 から 984 に広がった分で、92 (見出し) は 84 から、33 (札と棒の名前) は 30 から、79 (札の値) は 72 から広げた大きさ
        // ja: わたしの %@
        Text("My \(String(page.year))")
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 92, size: size)))
            .foregroundStyle(RecapColor.white.color)
            .lineLimit(1)
            // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
            .minimumScaleFactor(0.6)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 36, width: 984, height: 124, size: size), alignment: .leading)
        // 4 列 3 段。235.5: 984 の幅 (左右の余白 48 を除いた幅) に 14 の隙間で 4 枚を並べた 1 辺
        ForEach(0..<12, id: \.self) { index in
            recapSharePhoto(page: page, index: index, frame: recapShareFrame(x: 48 + CGFloat(index % 4) * (235.5 + 14), y: 172 + CGFloat(index / 4) * (235.5 + 14), width: 235.5, height: 235.5, size: size), cornerRadiusPixels: 20, size: size)
        }
        ForEach(recapShareNumbersTileFrames(includesPlacesAndPeople: includesPlacesAndPeople), id: \.tile) { entry in
            let placedFrame = recapShareFrame(x: entry.frame.minX, y: entry.frame.minY, width: entry.frame.width, height: entry.frame.height, size: size)
            switch entry.tile {
            case .photoCount:
                // ja: 撮った写真
                numbersTile(title: Text("Photos taken"), value: Text(verbatim: page.photoCount.formatted()), valueFont: .unboundedBlack, color: .lavender, frame: placedFrame, size: size)
            case .topMonth:
                numbersTile(
                    // ja: いちばん撮った月
                    title: Text("Top month"),
                    // "-": どの月も 0 枚で、いちばん撮った月が無いことを、札の形を崩さずに示す記号 (1 年のまとめのページと同じ)
                    value: Text(verbatim: topMonth.map { recapCalendar.standaloneMonthSymbols[$0 - 1] } ?? "-"),
                    valueFont: .zenKakuGothicNewBlack,
                    color: .lime,
                    frame: placedFrame,
                    size: size
                )
            case .placeCount:
                // ja: 場所
                numbersTile(title: Text("Places"), value: Text(verbatim: recapSharePlaceCountText(placeCount: page.placeCount)), valueFont: .unboundedBlack, color: .yellow, frame: placedFrame, size: size)
            case .highlightCount:
                // ja: 12 選
                numbersTile(title: Text("Top picks"), value: Text(verbatim: page.highlights.count.formatted()), valueFont: .unboundedBlack, color: .teal, frame: placedFrame, size: size)
            }
        }
        // 月ごとの枚数の棒。いちばん撮った月の棒を桃色にする (月ごとの枚数のページと同じ強調)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 28, size: size))
                .fill(RecapColor.white.color)
            // ja: 月ごと
            Text("By month")
                .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 33, size: size)))
                .foregroundStyle(RecapColor.ink.color)
                .recapSharePlaced(frame: recapShareFrame(x: 28, y: 20, width: 928, height: 54, size: size), alignment: .leading)
            // 336・94: 「月ごと」の行 (下の端 74) との間に 20 を空け、台 (460) の下に 30 の余白を残す、いちばん長い棒の高さと上の端。12: 月の数。66: 棒の幅。最初と最後の棒を台の内側の幅 928 の両端にそろえ、12 本を等しい間隔で並べる
            ForEach(Array(page.monthlyCounts.prefix(12).enumerated()), id: \.offset) { month, count in
                let barHeight = 336 * CGFloat(count) / CGFloat(maximumCount)
                RoundedRectangle(cornerRadius: recapShareScaled(designPixels: 8, size: size))
                    .fill((topMonth == month + 1 ? RecapColor.pink : RecapColor.ink).color)
                    .recapSharePlaced(frame: recapShareFrame(x: 28 + CGFloat(month) * (928 - 66) / 11, y: 94 + 336 - barHeight, width: 66, height: max(barHeight, 4), size: size))
            }
        }
        .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1370, width: 984, height: 460, size: size))
        recapShareAppMark(color: .lavender, designPixels: 30, size: size)
            .recapSharePlaced(frame: recapShareFrame(x: 48, y: 1842, width: 984, height: 60, size: size), alignment: .trailing)
    }
}

/// numbers の形の札。title (札の名前) と value (値。valueFont の書体) を color の札に載せ、frame (size の大きさの絵の中のポイント) に置く
@MainActor private func numbersTile(title: Text, value: Text, valueFont: RecapFont, color: RecapColor, frame: CGRect, size: CGSize) -> some View {
    // 8: 札の名前と値の間
    VStack(alignment: .leading, spacing: recapShareScaled(designPixels: 8, size: size)) {
        title
            // 33: numbersShareLayout の見出しのコメントに書いた約 1.1 倍の大きさ
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapShareScaled(designPixels: 33, size: size)))
            .lineLimit(1)
            // 0.5: 長い言語でも札の 1 行に収まるまで縮められる見当
            .minimumScaleFactor(0.5)
        value
            // 79: 名前と同じ約 1.1 倍の大きさ
            .font(valueFont.font(size: recapShareScaled(designPixels: 79, size: size)))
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
