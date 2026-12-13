import CoreGraphics
import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 月ごとの写真のページ (MonthlyPhotoCountPage) のタイルの形の、並べ方・色・現れ方のテスト
@MainActor
struct MonthlyPhotoCountPageTests {
    /// 2026 年の見本に近い月ごとの枚数。8 月がいちばん多く、6 月は 0 枚
    private let monthlyCounts = [86, 64, 152, 210, 98, 0, 143, 265, 120, 91, 58, 134]

    // MARK: - 並べ方

    /// 1 月が左上、3 月が上の段の右端、4 月が 2 段目の左端、12 月が右下に来て、12 月のタイルの右と下の端は並べる範囲の端に揃う
    @Test func tileFramesFollowCalendarOrder() {
        let area = CGRect(x: 20, y: 300, width: 360, height: 480)
        let gap: CGFloat = 8
        let january = monthlyTileFrame(monthIndex: 0, area: area, gap: gap)
        let march = monthlyTileFrame(monthIndex: 2, area: area, gap: gap)
        let april = monthlyTileFrame(monthIndex: 3, area: area, gap: gap)
        let december = monthlyTileFrame(monthIndex: 11, area: area, gap: gap)
        #expect(january.origin == area.origin)
        #expect(march.minY == area.minY)
        #expect(abs(march.maxX - area.maxX) < 0.001)
        #expect(april.minX == area.minX)
        #expect(abs(april.minY - (january.maxY + gap)) < 0.001)
        #expect(abs(december.maxX - area.maxX) < 0.001)
        #expect(abs(december.maxY - area.maxY) < 0.001)
    }

    /// 12 枚のタイルはどれも同じ大きさで、互いに重ならない
    @Test func tileFramesHaveSameSizeWithoutOverlap() {
        let area = CGRect(x: 20, y: 300, width: 360, height: 480)
        let frames = (0..<12).map { monthlyTileFrame(monthIndex: $0, area: area, gap: 8) }
        for frame in frames {
            #expect(abs(frame.width - frames[0].width) < 0.001)
            #expect(abs(frame.height - frames[0].height) < 0.001)
            #expect(area.insetBy(dx: -0.001, dy: -0.001).contains(frame))
        }
        for (index, frame) in frames.enumerated() {
            for other in frames[(index + 1)...] {
                #expect(!frame.insetBy(dx: 0.001, dy: 0.001).intersects(other))
            }
        }
    }

    // MARK: - 色

    /// いちばん多い月のタイルは桃色で、ほかの月は桃色にならない
    @Test func busiestMonthTileIsPink() {
        let busiest = busiestMonth(monthlyCounts: monthlyCounts)
        #expect(monthlyTileFillColor(monthlyCounts: monthlyCounts, monthIndex: 7, busiestMonth: busiest) == .pink)
        for monthIndex in 0..<12 where monthIndex != 7 {
            #expect(monthlyTileFillColor(monthlyCounts: monthlyCounts, monthIndex: monthIndex, busiestMonth: busiest) != .pink)
        }
    }

    /// 同じ枚数の月が並ぶ時は、ページの一文 (busiestMonth) と同じ早い月だけが桃色になる
    @Test func onlyEarlierMonthIsPinkOnTie() throws {
        let tiedCounts = [0, 40, 0, 0, 40, 0, 0, 0, 0, 0, 0, 10]
        let busiest = busiestMonth(monthlyCounts: tiedCounts)
        #expect(monthlyTileFillColor(monthlyCounts: tiedCounts, monthIndex: 1, busiestMonth: busiest) == .pink)
        // 同じ枚数の 5 月は桃色にならず、いちばん多い割合 (1) の白に近い地になる
        let may = try #require(monthlyTileFillColor(monthlyCounts: tiedCounts, monthIndex: 4, busiestMonth: busiest))
        #expect(may != .pink)
        #expect(abs(recapRelativeLuminance(color: may) - 1) < 0.001)
    }

    /// 0 枚の月と、12 個に足りない一覧の足りない月は、地を塗らない
    @Test func zeroAndMissingMonthsHaveNoFill() {
        #expect(monthlyTileFillColor(monthlyCounts: monthlyCounts, monthIndex: 5, busiestMonth: 8) == nil)
        #expect(monthlyTileFillColor(monthlyCounts: [3, 6], monthIndex: 2, busiestMonth: 2) == nil)
        #expect(monthlyTileFillColor(monthlyCounts: [], monthIndex: 0, busiestMonth: nil) == nil)
        #expect(monthlyTileFillColor(monthlyCounts: Array(repeating: 0, count: 12), monthIndex: 0, busiestMonth: nil) == nil)
    }

    /// 枚数の多い月ほどタイルの地が明るい (白に近い)
    @Test func moreCountsGiveBrighterTile() {
        let luminances = (0..<11).map { recapRelativeLuminance(color: monthlyTileFillColor(monthlyCounts: [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120], monthIndex: $0, busiestMonth: 12)!) }
        for (darker, brighter) in zip(luminances, luminances.dropFirst()) {
            #expect(darker < brighter)
        }
        // 1 枚の月も、地の青より明るく、青のページと見分けられる
        #expect(recapRelativeLuminance(color: monthlyTileFillColor(monthlyCounts: [1, 1_000], monthIndex: 0, busiestMonth: 2)!) > recapRelativeLuminance(color: .blue))
    }

    /// どの枚数の割合のタイルでも、文字の色は黒と白のうち地との明るさの比が大きい方で、比は 4.4 以上ある。
    /// 4.4: 黒 (ink 0x0B0B0B) と白の比が等しくなる明るさの地 (相対的な明るさ 約 0.19) で取れる比の下限 (約 4.43)。どの地でもこれより下がらない
    @Test func tileTextKeepsContrastForEveryRatio() {
        for step in 0...100 {
            let fill = monthlyTileFillColor(monthlyCounts: [step, 100], monthIndex: 0, busiestMonth: 2) ?? .blue
            let text = recapReadableTextColor(background: fill)
            #expect(recapContrastRatio(color: fill, otherColor: text) >= recapContrastRatio(color: fill, otherColor: text == .ink ? .white : .ink))
            #expect(recapContrastRatio(color: fill, otherColor: text) >= 4.4)
        }
        #expect(recapReadableTextColor(background: .white) == .ink)
        #expect(recapReadableTextColor(background: .blue) == .white)
        #expect(recapReadableTextColor(background: .pink) == .ink)
    }

    /// 明るさの比は WCAG 2 の式の値で、白と黒 (#000000) は 21、同じ色は 1、2 つを入れ替えても同じ
    @Test func contrastRatioFollowsWCAG() {
        // 0: 黒 (#000000) の成分
        #expect(abs(recapContrastRatio(color: .white, otherColor: RecapColor(red: 0, green: 0, blue: 0)) - 21) < 0.001)
        #expect(abs(recapContrastRatio(color: .pink, otherColor: .pink) - 1) < 0.001)
        #expect(recapContrastRatio(color: .blue, otherColor: .white) == recapContrastRatio(color: .white, otherColor: .blue))
    }

    // MARK: - 現れ方

    /// 出始めはどのタイルも現れておらず、countUpSeconds 秒でどのタイルも現れ終わる
    @Test func tilesAppearWithinCountUpSeconds() {
        for monthIndex in 0..<12 {
            #expect(monthlyTileAppearProgress(monthIndex: monthIndex, elapsedSeconds: 0, countUpSeconds: 1.2) == 0)
            #expect(monthlyTileAppearProgress(monthIndex: monthIndex, elapsedSeconds: 1.2, countUpSeconds: 1.2) == 1)
        }
    }

    /// 途中では 1 月から順に現れ、早い月ほど進んでいる。12 月は countUpSeconds の半分まで現れ始めない
    @Test func tilesAppearInMonthOrder() {
        let progresses = (0..<12).map { monthlyTileAppearProgress(monthIndex: $0, elapsedSeconds: 0.6, countUpSeconds: 1.2) }
        for (earlier, later) in zip(progresses, progresses.dropFirst()) {
            #expect(earlier >= later)
        }
        #expect(progresses[0] > progresses[11])
        #expect(progresses[0] == 1)
        #expect(progresses[11] == 0)
    }

    /// 数え上がりの秒数が 0 以下の時は動きを見せず、出始めから現れ終わっている
    @Test func tilesAreShownWithoutCountUp() {
        #expect(monthlyTileAppearProgress(monthIndex: 11, elapsedSeconds: 0, countUpSeconds: 0) == 1)
        #expect(monthlyTileAppearProgress(monthIndex: 0, elapsedSeconds: 0, countUpSeconds: -1) == 1)
    }

    /// ページの動きが終わる秒数 (書き出す画像と、次のページへ移る時の前のページの絵の秒数) では、どのタイルも現れ終わっている。
    /// ページの切り替わりの秒数が数え上がりの秒数より長い時も同じ
    @Test func tilesAreFullyShownWhenMotionFinishes() {
        var tuning = RecapTuning.standard
        tuning.pageTransitionSeconds = tuning.countUpSeconds * 2
        for tuning in [RecapTuning.standard, tuning] {
            for monthIndex in 0..<12 {
                #expect(monthlyTileAppearProgress(monthIndex: monthIndex, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning), countUpSeconds: tuning.countUpSeconds) == 1)
            }
        }
    }

    // MARK: - 数字の大きさ

    /// iPhone 17 (402 × 874) と iPhone SE (375 × 667) の画面で、5 桁の枚数 (99,999) はタイルの内側の幅に 1 行で収まり、
    /// 3 桁の枚数 (999) は縮めずに決めた大きさのまま収まる
    @Test(arguments: [CGSize(width: 402, height: 874), CGSize(width: 375, height: 667)])
    func tileNumbersFitInsideTile(size: CGSize) {
        registerRecapFonts()
        let numberWidth = monthlyTileFrame(monthIndex: 0, area: MonthlyPhotoCountPage.tilesArea(size: size), gap: recapScaled(mockPoints: MonthlyPhotoCountPage.tileGapMockPoints, size: size)).width - recapScaled(mockPoints: MonthlyPhotoCountPage.tilePaddingMockPoints, size: size) * 2
        let maximumSize = recapScaled(mockPoints: MonthlyPhotoCountPage.tileNumberMockPoints, size: size)
        let fiveDigitsSize = recapBigNumberFontSize(finalText: 99_999.formatted(), maximumSize: maximumSize, width: numberWidth)
        // 書体を登録できていないと幅が 0 と計られ、どの数字も収まると見えてしまうため、先に幅を計れることを確かめる
        #expect(recapBigNumberWidth(text: "99,999", fontSize: maximumSize) > 0)
        #expect(recapBigNumberWidth(text: 99_999.formatted(), fontSize: fiveDigitsSize) <= numberWidth)
        #expect(fiveDigitsSize < maximumSize)
        #expect(recapBigNumberFontSize(finalText: 999.formatted(), maximumSize: maximumSize, width: numberWidth) == maximumSize)
    }

    // MARK: - 描いた絵

    /// 書き出した画像で、いちばん多い月 (8 月) のタイルは桃色、0 枚の月 (6 月) のタイルの中は地の青、4 月のタイルは枚数の割合から決めた地の色になる。
    /// 棒の形にすると、4 月のタイルの右の端の 1 月の段の高さの場所 (タイルの形ではタイルの中) は、棒より上の地の青になる (調整する値で形が変わる)
    @Test func rendersTilesWithStyle() throws {
        registerRecapFonts()
        let size = CGSize(width: 1080, height: 1920)
        var tuning = RecapTuning.standard
        tuning.exportPixelWidth = Int(size.width)
        tuning.exportPixelHeight = Int(size.height)
        let page = MonthlyPhotoCountPage(year: 2026, monthlyCounts: monthlyCounts)
        let area = MonthlyPhotoCountPage.tilesArea(size: size)
        // image の、monthIndex 番目の月のタイルの右の端から内側の余白の半分だけ内側 (月の名前と枚数の文字が入らない場所) で、高さは rowMonthIndex 番目の月のタイルの真ん中の点の色
        func tilePixel(image: CGImage?, monthIndex: Int, rowMonthIndex: Int) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
            let gap = recapScaled(mockPoints: MonthlyPhotoCountPage.tileGapMockPoints, size: size)
            return try #require(
                rgbPixel(
                    image: image,
                    x: Int(monthlyTileFrame(monthIndex: monthIndex, area: area, gap: gap).maxX - recapScaled(mockPoints: MonthlyPhotoCountPage.tilePaddingMockPoints / 2, size: size)),
                    y: Int(monthlyTileFrame(monthIndex: rowMonthIndex, area: area, gap: gap).midY)
                )
            )
        }
        let image = renderRecapPageImage(page: page, tuning: tuning)
        #expect(isClose(pixel: try tilePixel(image: image, monthIndex: 7, rowMonthIndex: 7), color: .pink))
        #expect(isClose(pixel: try tilePixel(image: image, monthIndex: 5, rowMonthIndex: 5), color: .blue))
        #expect(isClose(pixel: try tilePixel(image: image, monthIndex: 3, rowMonthIndex: 3), color: monthlyTileFillColor(monthlyCounts: monthlyCounts, monthIndex: 3, busiestMonth: 8)!))

        tuning.monthlyPhotoCountStyle = .bars
        // 4 月のタイルの右の端の、上の段 (1 月の段) の高さの場所は、棒の形では棒より上の地の青
        #expect(isClose(pixel: try tilePixel(image: renderRecapPageImage(page: page, tuning: tuning), monthIndex: 3, rowMonthIndex: 0), color: .blue))
    }

    /// pixel の色が color と、成分ごとに 0.05 より近い (色の変換の誤差を許す)
    private func isClose(pixel: (red: UInt8, green: UInt8, blue: UInt8), color: RecapColor) -> Bool {
        abs(Double(pixel.red) / 255 - color.red) < 0.05 && abs(Double(pixel.green) / 255 - color.green) < 0.05 && abs(Double(pixel.blue) / 255 - color.blue) < 0.05
    }
}
