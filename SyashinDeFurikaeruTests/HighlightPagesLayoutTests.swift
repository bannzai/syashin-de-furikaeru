import CoreGraphics
import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 写真の格子の位置を決める処理 (recapGridCellFrame) のテスト
struct RecapGridCellFrameTests {
    /// 画面全体 (幅と高さが 1) を並べる範囲にする
    private let area = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// 12 枚を 3 列に並べると 4 段になり、最初の写真は範囲の左上、最後の写真は範囲の右下に付く
    @Test func twelvePhotosInThreeColumnsFillArea() {
        let first = recapGridCellFrame(index: 0, count: 12, columnCount: 3, area: area)
        let last = recapGridCellFrame(index: 11, count: 12, columnCount: 3, area: area)
        #expect(first.minX == 0)
        #expect(first.minY == 0)
        #expect(abs(last.maxX - 1) < 0.000_001)
        #expect(abs(last.maxY - 1) < 0.000_001)
        // 列の間は幅の 3%、段の間は高さの 2%
        #expect(abs(first.width - (1 - 0.03 * 2) / 3) < 0.000_001)
        #expect(abs(first.height - (1 - 0.02 * 3) / 4) < 0.000_001)
    }

    /// 列に割り切れない枚数 (5 枚を 3 列) は 2 段になり、6 枚目の場所は使わない
    @Test func remainderAddsRow() {
        let fifth = recapGridCellFrame(index: 4, count: 5, columnCount: 3, area: area)
        #expect(abs(fifth.maxY - 1) < 0.000_001)
        #expect(abs(fifth.height - (1 - 0.02) / 2) < 0.000_001)
        #expect(fifth.minX > 0)
        #expect(fifth.maxX < 1)
    }

    /// 段が多い時 (153 枚を 3 列で 51 段) も、段の間の合計を高さの 20% までに抑え、写真に高さが残り、最後の写真は範囲の下の端に付く
    @Test func manyRowsKeepPositivePhotoHeight() {
        let first = recapGridCellFrame(index: 0, count: 153, columnCount: 3, area: area)
        #expect(abs(first.height - (1 - 0.2 / 51 * 50) / 51) < 0.000_001)
        #expect(first.height > 0.01)
        #expect(abs(recapGridCellFrame(index: 152, count: 153, columnCount: 3, area: area).maxY - 1) < 0.000_001)
    }

    /// 枚数が 0 の時は 1 段、列の数が 0 以下の時は 1 列として扱い、範囲の外にはみ出さない
    @Test func zeroCountAndNonPositiveColumnsStayInArea() {
        #expect(recapGridCellFrame(index: 0, count: 0, columnCount: 3, area: area).height == 1)
        let singleColumn = recapGridCellFrame(index: 1, count: 2, columnCount: 0, area: area)
        #expect(singleColumn.width == 1)
        #expect(abs(singleColumn.maxY - 1) < 0.000_001)
    }

    /// 並べる範囲の位置 (左上が 0 でない) だけずらして置く
    @Test func offsetsByAreaOrigin() {
        #expect(recapGridCellFrame(index: 0, count: 1, columnCount: 1, area: CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.4)) == CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.4))
    }
}

/// ページ 5 の写真の置き場所 (monthlyHighlightPhotoFrames) のテスト
struct MonthlyHighlightPhotoFramesTests {
    /// 5 枚まではモックの置き方で、枚数と同じ数の場所を返す。0 枚の時は空
    @Test func upToFiveUsesMockLayout() {
        #expect(monthlyHighlightPhotoFrames(count: 0).isEmpty)
        // 22 / 390: モックの画面の左右の余白
        #expect(monthlyHighlightPhotoFrames(count: 1) == [CGRect(x: 22.0 / 390, y: 0.26, width: 0.5846, height: 0.3155)])
        #expect(monthlyHighlightPhotoFrames(count: 5).count == 5)
        #expect(monthlyHighlightPhotoFrames(count: 5)[4] == CGRect(x: 0.6615, y: 0.5847, width: 0.2821, height: 0.2253))
    }

    /// 6 枚以上は枚数と同じ数の場所を、モックの 5 枚が占める範囲の中に重ならずに返す (6 枚目以降が欠けない)
    @Test func sixOrMoreReturnsFramesForEveryPhotoInsideArea() {
        // 22 / 390: モックの画面の左右の余白。幅は左右の余白を除いた幅
        let area = CGRect(x: 22.0 / 390, y: 0.26, width: 1 - 44.0 / 390, height: 0.55)
        for count in [6, 7, 12] {
            let frames = monthlyHighlightPhotoFrames(count: count)
            #expect(frames.count == count)
            #expect(frames.allSatisfy { area.insetBy(dx: -0.000_001, dy: -0.000_001).contains($0) })
            #expect(Set(frames.map { "\($0.minX),\($0.minY)" }).count == count)
        }
    }
}

/// 開発者メニューの見本の評価の点数 (sampleRecapEvaluationContent) のテスト
struct SampleRecapEvaluationContentTests {
    /// 点数は 50〜99 に収まり、続けて 50 枚を評価する間は同じ点数が出ない (順位が見分けられる)。51 枚目からは同じ点数に戻る
    @Test func scoresStayInRangeAndDistinctForFiftyOrders() {
        let scores = (0..<100).map { sampleRecapEvaluationContent(order: $0).score }
        #expect(scores.allSatisfy { (50...99).contains($0) })
        #expect(Set(scores.prefix(50)).count == 50)
        #expect(scores[50] == scores[0])
    }

    /// 賞の名前に、1 から数えた番号が付く
    @Test func awardTitleHasOneBasedNumber() {
        #expect(sampleRecapEvaluationContent(order: 0).awardTitle == "見本の賞 1")
        #expect(sampleRecapEvaluationContent(order: 49).awardTitle == "見本の賞 50")
    }
}
