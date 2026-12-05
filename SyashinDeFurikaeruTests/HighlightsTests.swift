import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 評価の一覧からハイライトを作る処理 (highlights(evaluations:highlightCount:)) のテスト
struct HighlightsTests {
    /// identifier の写真に score の点数が付いた評価を作る。evaluatedAt は 2026-01-01 から secondsAfterStart 秒後
    private func evaluation(identifier: String, score: Int, secondsAfterStart: TimeInterval = 0) -> PhotoEvaluation {
        PhotoEvaluation(
            assetLocalIdentifier: identifier,
            score: score,
            awardTitle: "賞",
            comment: "講評",
            evaluatedAt: Date(timeIntervalSince1970: 1_767_225_600 + secondsAfterStart)
        )
    }

    /// 点数の高い順に、highlightCount 枚までが選ばれる
    @Test func takesHighestScoresUpToHighlightCount() {
        #expect(
            highlights(
                evaluations: [
                    evaluation(identifier: "low", score: 10),
                    evaluation(identifier: "high", score: 90),
                    evaluation(identifier: "middle", score: 50),
                ],
                highlightCount: 2
            ).map(\.assetLocalIdentifier) == ["high", "middle"]
        )
    }

    /// 点数が同じ写真は、先に評価が返った方が先に並ぶ
    @Test func ordersSameScoreByEarlierEvaluation() {
        #expect(
            highlights(
                evaluations: [
                    evaluation(identifier: "later", score: 70, secondsAfterStart: 10),
                    evaluation(identifier: "earlier", score: 70, secondsAfterStart: 0),
                ],
                highlightCount: 2
            ).map(\.assetLocalIdentifier) == ["earlier", "later"]
        )
    }

    /// 評価が highlightCount 枚より少ない時は、全部が選ばれる
    @Test func returnsAllWhenFewerThanHighlightCount() {
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: 12).count == 1)
    }

    /// highlightCount が 0 以下の時は、何も選ばれない
    @Test func returnsEmptyForNonPositiveHighlightCount() {
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: 0).isEmpty)
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: -1).isEmpty)
    }

    /// 評価が 1 件も無い時は、何も選ばれない
    @Test func returnsEmptyForNoEvaluations() {
        #expect(highlights(evaluations: [], highlightCount: 12).isEmpty)
    }

    /// 評価がちょうど highlightCount 枚の時は、全部が点数の高い順に選ばれる
    @Test func returnsAllWhenCountEqualsHighlightCount() {
        #expect(
            highlights(
                evaluations: [
                    evaluation(identifier: "low", score: 10),
                    evaluation(identifier: "high", score: 90),
                ],
                highlightCount: 2
            ).map(\.assetLocalIdentifier) == ["high", "low"]
        )
    }
}
