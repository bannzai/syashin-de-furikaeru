import SwiftUI

/// 人のページの丸の直径 (モックのポイント)。前の人ほど大きい。132〜56: モックの「04 人」の 6 つの丸。50・44: モックに無い 7 人目・8 人目に、後ろの丸の小さくなり方を続けた見当
nonisolated private let personCircleMockDiameters: [CGFloat] = [132, 104, 88, 76, 64, 56, 50, 44]

/// 写真の多い順で index 番目 (0 から) の人の丸の、モックの上の直径 (ポイント)。モックに無い 9 人目以降は、いちばん小さい丸と同じ
nonisolated func personCircleMockDiameter(index: Int) -> CGFloat {
    personCircleMockDiameters[min(index, personCircleMockDiameters.count - 1)]
}

/// 人のページの丸を、幅 rowWidth (ポイント) の行に前から順に詰めて並べる時の、行ごとの丸の番号。丸と丸の間は spacing (ポイント)。
/// 行に入らない丸は次の行に送る (1 つの丸だけで幅を超える時も、その丸だけの行にする)。diameters が空の時は空
nonisolated func peoplePageRows(diameters: [CGFloat], rowWidth: CGFloat, spacing: CGFloat) -> [[Int]] {
    var rows: [[Int]] = []
    var currentWidth: CGFloat = 0
    for (index, diameter) in diameters.enumerated() {
        if let last = rows.indices.last, currentWidth + spacing + diameter <= rowWidth {
            rows[last].append(index)
            currentWidth += spacing + diameter
        } else {
            rows.append([index])
            currentWidth = diameter
        }
    }
    return rows
}

/// 振り返りのページ 4。今年一緒に写った人 (people) を写真の多い順に、顔を切り抜いた丸と枚数で並べる。見た目はモックの「04 人」。
/// 名前は出さない (写真ライブラリの人の名前を読まず、顔は端末の中で束ねただけのため)。顔を切り抜けなかった人の丸は色で塗る。
/// モックの下の行「丸は顔の写真が入る場所 名前は出ない」はモックの説明書きで、出さない。
/// 振り返りは顔を調べ終えるのを待たずに開くため、調べている間は探していることを、調べ終えて誰もいなかった時は見つからなかったことを、丸の代わりに書く
nonisolated struct PeoplePage: RecapPage {
    /// 写真の多い順の人。顔を調べている間は nil、調べ終えて誰も束ねられなかった時は空
    let people: [RecapPerson]?

    /// 小さい見出しの上の端 (画面の高さに対する割合)。0.13: ページ 2・3 の見出しと同じ、上の進み具合の線とページの名前の行の下
    private static let smallHeadingTop = 0.13
    /// 小さい見出しの高さ (画面の高さに対する割合)。0.04: 26 ポイントの見出しの 1 行 (行の高さ 1.3 倍) が入る高さ
    private static let smallHeadingHeight = 0.04
    /// 大きい見出しの高さ (画面の高さに対する割合)。0.165: 64 ポイントの見出しの 2 行 (行の高さ 1.05 倍) が入る高さ
    private static let bigHeadingHeight = 0.165
    /// 丸を並べる間の上下の余白 (画面の高さに対する割合)。0.02: 見出しと丸、丸と画面の下の端がくっついて見えない間の見当
    private static let circlesMargin = 0.02
    /// 丸と丸の横の間 (モックのポイント)。18: モックの gap の横
    private static let columnMockSpacing: CGFloat = 18
    /// 丸の行と行の間 (モックのポイント)。14: モックの gap の縦
    private static let rowMockSpacing: CGFloat = 14
    /// 枚数の文字の大きさ (モックのポイント)。11: モックの枚数の font-size
    private static let countMockFontSize: CGFloat = 11
    /// 丸と枚数の間 (モックのポイント)。6: モックの gap
    private static let countMockGap: CGFloat = 6
    /// 顔を切り抜けなかった人の丸の色。前の人から順に使う。モックの丸の色 (黒・白・ピンク・青・黄・薄い紫) の後に、ほかのページの色を続けた
    private static let circleColors: [RecapColor] = [.ink, .white, .pink, .blue, .yellow, .lavender, .orange, .teal]

    /// size の画面で、丸を並べる間の上の端 (ポイント)
    static func circlesTop(size: CGSize) -> CGFloat {
        size.height * (smallHeadingTop + smallHeadingHeight + bigHeadingHeight + circlesMargin)
    }

    /// size の画面で、丸を並べる間の下の端 (ポイント)
    static func circlesBottom(size: CGSize) -> CGFloat {
        size.height * (1 - circlesMargin)
    }

    /// size の画面に personCount 人の丸を並べる時の、丸の大きさの倍率 (モックの大きさに対する比) と行ごとの丸の番号。
    /// モックの大きさ (1 倍) で circlesTop から circlesBottom の間に収まらない時は、収まるまで 0.9 倍ずつ小さくする
    static func circleLayout(personCount: Int, size: CGSize) -> (scale: CGFloat, rows: [[Int]]) {
        let mockDiameters = (0..<personCount).map { personCircleMockDiameter(index: $0) }
        var scale: CGFloat = 1
        while true {
            let rows = peoplePageRows(
                diameters: mockDiameters.map { recapScaled(mockPoints: $0 * scale, size: size) },
                rowWidth: size.width * recapPageContentWidth,
                spacing: recapScaled(mockPoints: columnMockSpacing * scale, size: size)
            )
            // 0.3: これより小さくすると枚数の文字が読めない見当。人数は RecapTuning.peopleCount で決まり、既定の 8 人では 1 倍で収まる
            if circlesHeight(rows: rows, mockDiameters: mockDiameters, scale: scale, size: size) <= circlesBottom(size: size) - circlesTop(size: size) || scale < 0.3 {
                return (scale, rows)
            }
            scale *= 0.9
        }
    }

    /// size の画面で、モックの直径 mockDiameters の丸を倍率 scale で rows の行に並べた時の、行の全体の高さ (ポイント。行の高さはその行のいちばん大きい丸と枚数の行)
    static func circlesHeight(rows: [[Int]], mockDiameters: [CGFloat], scale: CGFloat, size: CGSize) -> CGFloat {
        var height = recapScaled(mockPoints: rowMockSpacing * scale, size: size) * CGFloat(max(rows.count - 1, 0))
        for row in rows {
            height += recapScaled(mockPoints: (row.map { mockDiameters[$0] }.max() ?? 0) * scale, size: size)
            height += countRowHeight(size: size, scale: scale)
        }
        return height
    }

    /// size の画面で、倍率 scale の丸の下の枚数の行の高さ (丸との間を含む。ポイント)。1.4: 枚数の文字の行の高さの、文字の大きさに対する比の見当
    private static func countRowHeight(size: CGSize, scale: CGFloat) -> CGFloat {
        recapScaled(mockPoints: (countMockFontSize * 1.4 + countMockGap) * scale, size: size)
    }

    /// 緑
    var backgroundColor: RecapColor {
        .green
    }

    /// 黒
    var foregroundColor: RecapColor {
        .ink
    }

    /// 人
    var pageName: LocalizedStringResource {
        // ja: 人
        "People"
    }

    /// 動く要素は無い (前のページの四角は消えていく)
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        []
    }

    /// 見出しと、人ごとの丸と数え上がる枚数。丸は行に詰めて、行ごとに左右の中央に、行の全体を丸を並べる間の上下の中央に置く
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        guard let people, !people.isEmpty else {
            return AnyView(
                statusContent(size: size, isFinding: people == nil, elapsedSeconds: elapsedSeconds)
                    .foregroundStyle(foregroundColor.color)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            )
        }
        let layout = Self.circleLayout(personCount: people.count, size: size)
        return AnyView(
            ZStack(alignment: .topLeading) {
                // ja: この人たちと
                Text("With these people")
                    // 26: モックの小さい見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 26, size: size)))
                    .lineLimit(1)
                    // 0.6: 長い言語でも 1 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.6)
                    .frame(width: size.width * recapPageContentWidth, height: size.height * Self.smallHeadingHeight, alignment: .topLeading)
                    .offset(x: size.width * recapPageSideInset, y: size.height * Self.smallHeadingTop)
                // ja: たくさん
                //
                // 写ってた
                Text("Seen in so many\nof your photos")
                    // 64: モックの大きい見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 64, size: size)))
                    // 1.05: モックの line-height。SwiftUI の行の間は文字の大きさに足す分で指定する
                    .lineSpacing(recapScaled(mockPoints: 64 * 0.05, size: size))
                    .lineLimit(2)
                    // 0.4: 長い言語でも 2 行に収まるまで縮められる見当
                    .minimumScaleFactor(0.4)
                    .frame(width: size.width * recapPageContentWidth, height: size.height * Self.bigHeadingHeight, alignment: .topLeading)
                    .offset(x: size.width * recapPageSideInset, y: size.height * (Self.smallHeadingTop + Self.smallHeadingHeight))
                VStack(spacing: recapScaled(mockPoints: Self.rowMockSpacing * layout.scale, size: size)) {
                    ForEach(Array(layout.rows.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .center, spacing: recapScaled(mockPoints: Self.columnMockSpacing * layout.scale, size: size)) {
                            ForEach(row, id: \.self) { index in
                                personCircle(person: people[index], index: index, scale: layout.scale, size: size, elapsedSeconds: elapsedSeconds, tuning: tuning)
                            }
                        }
                    }
                }
                .frame(width: size.width * recapPageContentWidth, height: Self.circlesBottom(size: size) - Self.circlesTop(size: size))
                .offset(x: size.width * recapPageSideInset, y: Self.circlesTop(size: size))
            }
            .foregroundStyle(foregroundColor.color)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        )
    }

    /// 顔を調べている間 (isFinding が true) と、調べ終えて誰もいなかった時に、丸の代わりに出す見出しと一言。
    /// 見出しの位置と大きさは人がいる時の見出しと同じにし、調べている間は、丸を並べる間の上下の中央に、elapsedSeconds で順に濃くなる 3 つの点を置く
    @MainActor private func statusContent(size: CGSize, isFinding: Bool, elapsedSeconds: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Group {
                if isFinding {
                    // ja: この人たちと
                    Text("With these people")
                } else {
                    // ja: 一緒に写った人
                    Text("People in your photos")
                }
            }
            // 26: モックの小さい見出しの大きさ (人がいる時の見出しと同じ)
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 26, size: size)))
            .lineLimit(1)
            // 0.6: 人がいる時の見出しと同じ縮め方
            .minimumScaleFactor(0.6)
            .frame(width: size.width * recapPageContentWidth, height: size.height * Self.smallHeadingHeight, alignment: .topLeading)
            .offset(x: size.width * recapPageSideInset, y: size.height * Self.smallHeadingTop)
            Group {
                if isFinding {
                    // ja: 顔を
                    //
                    // 探しています
                    Text("Looking for\nfaces…")
                } else {
                    // ja: 顔が
                    //
                    // 見つからなかった
                    Text("No faces\nfound")
                }
            }
            // 64: モックの大きい見出しの大きさ (人がいる時の見出しと同じ)
            .font(RecapFont.zenKakuGothicNewBlack.font(size: recapScaled(mockPoints: 64, size: size)))
            // 1.05: モックの line-height。人がいる時の見出しと同じ
            .lineSpacing(recapScaled(mockPoints: 64 * 0.05, size: size))
            .lineLimit(2)
            // 0.4: 人がいる時の見出しと同じ縮め方
            .minimumScaleFactor(0.4)
            .frame(width: size.width * recapPageContentWidth, height: size.height * Self.bigHeadingHeight, alignment: .topLeading)
            .offset(x: size.width * recapPageSideInset, y: size.height * (Self.smallHeadingTop + Self.smallHeadingHeight))
            if isFinding {
                // ProgressView は使わず、SwiftUI の図形だけで描く。ProgressView は画像の書き出し (ImageRenderer) で描けず、共有する画像に禁止の印が出たため (CI の画像の書き出しで確かめた)
                // 18: 点の直径と同じ間隔にし、3 つの点が 1 つの印にまとまって見える見当
                HStack(spacing: recapScaled(mockPoints: 18, size: size)) {
                    ForEach(0..<3, id: \.self) { dotIndex in
                        Circle()
                            // 18: 見出しの文字 (64) の点の大きさに釣り合う見当
                            .frame(width: recapScaled(mockPoints: 18, size: size), height: recapScaled(mockPoints: 18, size: size))
                            .opacity(Self.findingDotOpacity(dotIndex: dotIndex, elapsedSeconds: elapsedSeconds))
                    }
                }
                .frame(width: size.width * recapPageContentWidth, height: Self.circlesBottom(size: size) - Self.circlesTop(size: size))
                .offset(x: size.width * recapPageSideInset, y: Self.circlesTop(size: size))
                .accessibilityIdentifier("recap_people_finding")
            }
        }
    }

    /// 顔を調べている間に並べる 3 つの点のうち dotIndex 番目 (0 から) の、elapsedSeconds 秒の時の不透明度 (0.25〜1)。点は左から順に 1 つずつ濃くなる
    nonisolated static func findingDotOpacity(dotIndex: Int, elapsedSeconds: Double) -> Double {
        // 0.4: 1 つの点が濃い間の秒数。3 つで 1.2 秒の周期になり、止まって見えない速さの見当
        // 0.25: 薄い点も緑の地の上で見える見当
        Int((max(elapsedSeconds, 0) / 0.4).rounded(.down)) % 3 == dotIndex ? 1 : 0.25
    }

    /// 写真の多い順で index 番目 (0 から) の人 person の、顔の丸 (切り抜けなかった時は色の丸) と、その下の数え上がる枚数
    @MainActor private func personCircle(person: RecapPerson, index: Int, scale: CGFloat, size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> some View {
        let diameter = recapScaled(mockPoints: personCircleMockDiameter(index: index) * scale, size: size)
        let countedUpPhotoCount = recapCountedUpValue(target: person.photoCount, elapsedSeconds: elapsedSeconds, countUpSeconds: tuning.countUpSeconds)
        // 枚数は丸の下の重ね (overlay) に置き、並べる幅を丸の直径だけにする (peoplePageRows が丸の直径で行を折り返すのと合わせ、横に並べる時に枚数の文字の幅で丸どうしの幅の配り方が変わって文字が縮まないようにする)
        return Group {
            if let faceImage = person.faceImage {
                Image(decorative: faceImage, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Self.circleColors[index % Self.circleColors.count].color
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .frame(height: diameter + Self.countRowHeight(size: size, scale: scale), alignment: .top)
        .overlay(alignment: .bottom) {
            // ja: %lld 枚
            Text("\(countedUpPhotoCount) photos")
                .font(RecapFont.unboundedBlack.font(size: recapScaled(mockPoints: Self.countMockFontSize * scale, size: size)))
                .lineLimit(1)
                // 0.5: 枚数の桁が多くても隣の人の枚数と重ならないように縮める下限の見当
                .minimumScaleFactor(0.5)
                // 丸の直径に丸どうしの横の間の半分を足した幅: 両隣の枚数との間に、丸どうしの間の半分のすき間が残る
                // (間をまるごと足すと、小さい丸が並ぶ行で隣の枚数と字が接した。CI のスナップショットで確認)
                .frame(width: diameter + recapScaled(mockPoints: Self.columnMockSpacing * scale, size: size) / 2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
