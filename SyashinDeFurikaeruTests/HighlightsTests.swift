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

    @Test func returnsAllWhenFewerThanHighlightCount() {
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: 12).count == 1)
    }

    @Test func returnsEmptyForNonPositiveHighlightCount() {
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: 0).isEmpty)
        #expect(highlights(evaluations: [evaluation(identifier: "only", score: 1)], highlightCount: -1).isEmpty)
    }
}
