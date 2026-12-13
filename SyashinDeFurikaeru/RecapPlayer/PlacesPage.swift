import SwiftUI

/// モックの地名の文字の大きさ (モックのポイント)。52: モックの「03 行った場所」の地名の font-size
nonisolated private let placeNameMockPoints: CGFloat = 52

/// 振り返りのページ 3。今年行った場所 (places) を月の順に地名で縦に並べ、いくつの場所で撮ったかの数を数え上げる。見た目はモックの「03 行った場所」。
/// 地図 (map) がある時は、見出しの下に撮った場所を塗った地図を出し、地名の行はその下に並べる (issue #93)。
/// モックの下の行「いちばん遠くは」は出さない (どこから遠いかの基準になる自宅の場所を、アプリは持たないため)
nonisolated struct PlacesPage: RecapPage {
    /// 月の順の、地名を付けた場所 (1 つ以上)
    let places: [RecapPlace]
    /// 撮った場所を塗った地図。陸地の形を読めなかった時は nil で、地図なしのページ (地名の行だけ) にする
    let map: RecapPlacesMap?

    /// 見出しの上の端 (画面の高さに対する割合)。0.13: ページ 2 の見出しと同じ、上の進み具合の線とページの名前の行の下
    static let headingTop = 0.13
    /// 見出しの高さ (画面の高さに対する割合)。0.09: 26 ポイントの見出しの 2 行 (行の高さ 1.3 倍) が入る高さ
    static let headingHeight = 0.09
    /// 右下の四角の位置と大きさ。モックの右下の 72 ポイントの四角 (右の余白 22。下の端はページ 1 の四角と同じ)。幅 402・高さ 874 の画面 (iPhone 17) に対する割合
    private static let panelFrame = CGRect(x: 0.759, y: 0.876, width: 0.185, height: 0.085)
    /// 地名の文字の大きさに対する、地名の 1 行の高さの比。1.08: モックの地名の行の高さ (line-height 1.08)
    private static let placeLineHeightRatio = 1.08
    /// 月の印の幅 (モックのポイント)。40: モックの月の印の幅
    private static let monthLabelMockWidth: CGFloat = 40
    /// 月の印と地名の間 (モックのポイント)。12: モックの gap
    private static let monthLabelMockGap: CGFloat = 12
    /// 地図の高さの上限 (画面の高さに対する割合)。0.36: 縦長の画面 (iPhone) では地図の幅が画面の幅いっぱいになり、共有の画像 (9:16) では地図の下にモックの半分の大きさの地名の行が 6 行入る高さが残る見当
    private static let mapMaximumHeight = 0.36
    /// 地図と地名の行の間 (画面の高さに対する割合)。0.02: 見出しと地名の行の間 (rowsTop の 0.02) と同じ
    private static let mapRowsGap = 0.02
    /// 地名の行を 2 列・3 列に分ける前の、1 行の高さの下限 (モックのポイント)。30: 1 列のままではこれより小さくなる時に列を分ける。地名が 30 ポイントより小さいと、地図の円より目に入らなくなる見当
    private static let minimumSingleColumnRowMockPoints: CGFloat = 30
    /// 地名の行を分ける列の数の上限。3: 3 列で地名の幅が画面の幅の 4 分の 1 ほどになり、それより細くすると長い地名が読めない大きさまで縮むため
    private static let maximumColumnCount = 3

    /// size の画面に描く地図の位置と大きさ (ポイント)。見出しの下 (地図が無い時に地名の行が始まる位置) に、地図の幅と高さの比 (recapPlacesMapAspectRatio) で、ページの中身の幅いっぱいか、高さの上限 (mapMaximumHeight) まで。幅いっぱいにならない時は左右の真ん中に置く
    static func mapFrame(size: CGSize) -> CGRect {
        let height = min(size.width * recapPageContentWidth / recapPlacesMapAspectRatio, size.height * mapMaximumHeight)
        return CGRect(x: (size.width - height * recapPlacesMapAspectRatio) / 2, y: rowsTop(size: size), width: height * recapPlacesMapAspectRatio, height: height)
    }

    /// size の画面で、地名の行を並べる間の上の端 (ポイント)。地図がある時 (hasMap) は地図の下
    static func rowsTop(size: CGSize, hasMap: Bool) -> CGFloat {
        hasMap ? mapFrame(size: size).maxY + size.height * mapRowsGap : rowsTop(size: size)
    }

    /// size の画面に rowCount 行を並べる時の列の数。地図が無い時は 1 列 (地図を足す前のページと同じ)。
    /// 地図がある時は、1 行の高さが minimumSingleColumnRowMockPoints 以上になるいちばん少ない列の数で、maximumColumnCount 列でも足りない時は maximumColumnCount
    static func columnCount(rowCount: Int, size: CGSize, hasMap: Bool) -> Int {
        guard hasMap else { return 1 }
        let height = rowsBottom(size: size) - rowsTop(size: size, hasMap: true)
        return (1...maximumColumnCount).first { columnCount in
            height / Double((max(rowCount, 1) + columnCount - 1) / columnCount) >= recapScaled(mockPoints: minimumSingleColumnRowMockPoints, size: size)
        } ?? maximumColumnCount
    }

    /// size の画面に rowCount 行を columnCount (columnCount(rowCount:size:hasMap:)) 列に分けて並べる時の 1 行の高さ (ポイント)。
    /// モックの大きさ (52 ポイントの地名) の行を上限にし、それでは収まらない時は、全部の行が収まる高さにする
    static func rowHeight(rowCount: Int, size: CGSize, hasMap: Bool) -> CGFloat {
        let columnCount = columnCount(rowCount: rowCount, size: size, hasMap: hasMap)
        return min(
            recapScaled(mockPoints: placeNameMockPoints, size: size) * placeLineHeightRatio,
            (rowsBottom(size: size) - rowsTop(size: size, hasMap: hasMap)) / Double((max(rowCount, 1) + columnCount - 1) / columnCount)
        )
    }

    /// size の画面で、列と列の間、月の印と地名の間 (ポイント)
    static func columnGap(size: CGSize) -> CGFloat {
        recapScaled(mockPoints: monthLabelMockGap, size: size)
    }

    /// size の画面に rowCount 行を columnCount (columnCount(rowCount:size:hasMap:)) 列に分けて並べる時の 1 列の幅 (ポイント)。ページの中身の幅から列の間を除いて等分する
    static func columnWidth(rowCount: Int, size: CGSize, hasMap: Bool) -> CGFloat {
        let columnCount = columnCount(rowCount: rowCount, size: size, hasMap: hasMap)
        return (size.width * recapPageContentWidth - columnGap(size: size) * Double(columnCount - 1)) / Double(columnCount)
    }

    /// size の画面に rowCount 行を並べる時の月の印の幅 (ポイント)。列を分けた時は、列の幅の 4 分の 1 までにする (地名の幅を残すため)
    static func monthLabelWidth(rowCount: Int, size: CGSize, hasMap: Bool) -> CGFloat {
        min(recapScaled(mockPoints: monthLabelMockWidth, size: size), columnWidth(rowCount: rowCount, size: size, hasMap: hasMap) / 4)
    }

    /// size の画面に rowCount 行を並べる時の、1 つの地名を描く幅 (ポイント)。列の幅から月の印と、月の印と地名の間を除いた幅
    static func nameWidth(rowCount: Int, size: CGSize, hasMap: Bool) -> CGFloat {
        columnWidth(rowCount: rowCount, size: size, hasMap: hasMap) - monthLabelWidth(rowCount: rowCount, size: size, hasMap: hasMap) - columnGap(size: size)
    }

    /// size の画面に rowCount 行を並べる時に、地名 name を描く文字の大きさ (ポイント)。
    /// 行の高さに合わせた大きさで地名の幅 (nameWidth(rowCount:size:hasMap:)) に収まる時はその大きさで、収まらない時は、その地名だけ幅に収まるまで下限を置かずに小さくする (issue #112)
    @MainActor static func placeNameFontSize(name: String, rowCount: Int, size: CGSize, hasMap: Bool) -> CGFloat {
        recapFittingFontSize(
            text: name,
            font: .zenKakuGothicNewBlack,
            maximumSize: rowHeight(rowCount: rowCount, size: size, hasMap: hasMap) / placeLineHeightRatio,
            kerningRatio: 0,
            width: nameWidth(rowCount: rowCount, size: size, hasMap: hasMap)
        )
    }

    /// size の画面で、地名の行を並べる間の上の端 (ポイント)。0.02: 見出しの 2 行目と 1 行目の地名がくっついて見えない間の見当
    static func rowsTop(size: CGSize) -> CGFloat {
        size.height * (headingTop + headingHeight + 0.02)
    }

    /// size の画面で、地名の行を並べる間の下の端 (ポイント)。0.015: 右下の四角を傾けた時に上の角が四角の枠より上に出る分 (画面の高さの約 0.007) に、行と四角の間の隙間を足した値。重ならないことは placesPageRowsFitBetweenHeadingAndPanel が確かめる
    static func rowsBottom(size: CGSize) -> CGFloat {
        size.height * (panelFrame.minY - 0.015)
    }

    /// 薄い紫
    var backgroundColor: RecapColor {
        .lavender
    }

    /// 黒
    var foregroundColor: RecapColor {
        .ink
    }

    /// 場所
    var pageName: LocalizedStringResource {
        // ja: 場所
        "Places"
    }

    /// 右下の傾いた四角 (前のページの四角がここへ動く)
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [
            RecapHeroElement(
                id: recapPanelHeroElementID,
                // 0.046: モックの四角の角の丸み (18 / 390)
                kind: .roundedRectangle(cornerRadius: 0.046),
                frame: Self.panelFrame,
                color: .ink,
                // -10: モックの四角の傾き (rotate(-10deg))
                rotationDegrees: -10
            )
        ]
    }

    /// 数え上がる場所の数の見出しと、地図 (map がある時) と、月の印と地名の行。行は見出しか地図の下から四角の上までの間に、上下の中央に置く。
    /// 行が多くてモックの大きさ (52 ポイント) では収まらない時は、地図がある時は列を分け (columnCount)、それでも収まらない時は全部の行が収まるまで地名の文字を小さくする。
    /// 列を分けた時は、月の順に 1 列目の上から下へ、次の列へと並べる。地名が長くて幅に収まらない時は、その行だけ幅に収まるまで小さくする
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        let rowsTop = Self.rowsTop(size: size, hasMap: map != nil)
        let rowsBottom = Self.rowsBottom(size: size)
        let columnCount = Self.columnCount(rowCount: places.count, size: size, hasMap: map != nil)
        let rowCountPerColumn = (places.count + columnCount - 1) / columnCount
        let rowHeight = Self.rowHeight(rowCount: places.count, size: size, hasMap: map != nil)
        let nameFontSize = rowHeight / Self.placeLineHeightRatio
        let columnGap = Self.columnGap(size: size)
        let columnWidth = Self.columnWidth(rowCount: places.count, size: size, hasMap: map != nil)
        let monthLabelWidth = Self.monthLabelWidth(rowCount: places.count, size: size, hasMap: map != nil)
        let nameWidth = Self.nameWidth(rowCount: places.count, size: size, hasMap: map != nil)
        let countedUpPlaceCount = recapCountedUpValue(target: recapPlaceCount(places: places), elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
        let mapFrame = Self.mapFrame(size: size)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: 今年は %lld の街で
                //
                // シャッターを切った
                Text("You shot in \(countedUpPlaceCount) places this year")
                    // 26: モックの見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 26, size: size)))
                    .lineLimit(2)
                    // 0.6: 長い言語でも 2 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    .frame(width: size.width * recapPageContentWidth, height: size.height * Self.headingHeight, alignment: .topLeading)
                    .offset(x: size.width * recapPageSideInset, y: size.height * Self.headingTop)
                if let map {
                    RecapPlacesMapView(map: map, size: mapFrame.size, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
                        .offset(x: mapFrame.minX, y: mapFrame.minY)
                }
                HStack(alignment: .top, spacing: columnGap) {
                    ForEach(0..<columnCount, id: \.self) { column in
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(places.enumerated().dropFirst(column * rowCountPerColumn).prefix(rowCountPerColumn)), id: \.offset) { index, place in
                                HStack(alignment: .firstTextBaseline, spacing: columnGap) {
                                    Text(verbatim: recapCalendar.shortMonthSymbols[place.month - 1])
                                        // 12: モックの月の印の大きさ。地名がそれより小さくなる時は地名に合わせる
                                        .font(RecapFont.unboundedBlack.font(size: min(recapScaled(mockPoints: 12, size: size), nameFontSize)))
                                        .lineLimit(1)
                                        // 0.5: 長い月の名前 (英語の省略形等) も幅に収める
                                        .minimumScaleFactor(0.5)
                                        .frame(width: monthLabelWidth, alignment: .leading)
                                    ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                                        // 縮めない地名の大きさの見えない文字。地名が縮んだ行も、行の高さと月の印の高さの位置をほかの行とそろえるため
                                        Text(verbatim: "0")
                                            .font(RecapFont.zenKakuGothicNewBlack.font(size: nameFontSize))
                                            .lineLimit(1)
                                            .hidden()
                                        // モックのとおり、2 行目から 1 行おきに縁取りの文字にする
                                        RecapPlaceName(
                                            name: place.name,
                                            fontSize: Self.placeNameFontSize(name: place.name, rowCount: places.count, size: size, hasMap: map != nil),
                                            color: foregroundColor,
                                            backgroundColor: backgroundColor,
                                            isOutlined: index % 2 == 1
                                        )
                                    }
                                    .frame(width: nameWidth, alignment: .leading)
                                }
                                .frame(height: rowHeight)
                            }
                        }
                        .frame(width: columnWidth, alignment: .topLeading)
                    }
                }
                .frame(width: size.width * recapPageContentWidth, height: rowsBottom - rowsTop, alignment: .leading)
                .offset(x: size.width * recapPageSideInset, y: rowsTop)
            }
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }
}

/// 行った場所のページの見出しで数える場所の数。同じ地名は月が違っても 1 つと数える (同じ街に何度行っても、行った街の数は増えないため)
nonisolated func recapPlaceCount(places: [RecapPlace]) -> Int {
    Set(places.map(\.name)).count
}

/// 行った場所のページの 1 つの地名。1 行で描く。fontSize には幅に収まる大きさ (PlacesPage.placeNameFontSize(name:rowCount:size:hasMap:)) を渡す。
/// isOutlined が true の時は、モックの縁取りの文字 (-webkit-text-stroke 2px) のように、color の縁の内側を backgroundColor で塗る。
/// 縁は、同じ文字を周りの向きへずらして color で描き、その上に backgroundColor の文字を重ねて作る (画像の書き出し (ImageRenderer) でも同じ絵になるよう、SwiftUI の描画だけで作るため)
struct RecapPlaceName: View {
    /// 地名
    let name: String
    /// 文字の大きさ (ポイント)
    let fontSize: CGFloat
    /// 文字 (縁取りの時は縁) の色
    let color: RecapColor
    /// 縁取りの時に、文字の内側を塗る色 (ページの背景色)
    let backgroundColor: RecapColor
    /// 縁取りの文字にするか
    let isOutlined: Bool

    /// 縁をずらして描く向きの数。16: 地名の大きさ (いちばん大きくて 52 ポイント) で縁が途切れて見えない数
    private static let outlineDirectionCount = 16

    /// 地名の文字。縁取りの時は、縁の文字を重ねた上に内側の文字を描く
    var body: some View {
        // 2: モックの縁の太さ (2px)。モックの地名の大きさに対する比にし、行が多くて文字を小さくした時は縁も細くする
        let outlineWidth = fontSize * 2 / placeNameMockPoints
        ZStack {
            if isOutlined {
                ForEach(0..<Self.outlineDirectionCount, id: \.self) { direction in
                    let angle = 2 * Double.pi * Double(direction) / Double(Self.outlineDirectionCount)
                    nameText.foregroundStyle(color.color).offset(x: outlineWidth * cos(angle), y: outlineWidth * sin(angle))
                        .accessibilityHidden(true)
                }
            }
            nameText.foregroundStyle((isOutlined ? backgroundColor : color).color)
        }
    }

    /// 地名の 1 行の文字 (色を付ける前)
    private var nameText: some View {
        Text(verbatim: name)
            .font(RecapFont.zenKakuGothicNewBlack.font(size: fontSize))
            .lineLimit(1)
            // 0.3: fontSize は計った幅で決めるため、描いた幅が計った幅とわずかに違って収まらない時に省略せず縮める分。計った幅との違いは recapFittingFontSize の余り (2%) ほどで、0.3 倍まで縮むことは無い
            .minimumScaleFactor(0.3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
