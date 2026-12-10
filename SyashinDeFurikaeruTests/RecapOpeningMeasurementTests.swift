import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 開発者メニューの「開くまでの時間を測る」の評価の保存先 (recapOpeningMeasurementStore(generation:usesPhotoLibrary:skipsPCC:)) のテスト
struct RecapOpeningMeasurementStoreTests {
    /// このテストだけが使う保存先の番号。ほかのテストと、開発者メニューで測った評価と重ならないよう、使われない大きさの乱数にする
    private let generation = Int.random(in: 1_000_000_000...2_000_000_000)

    /// identifier の写真の評価
    private func evaluation(identifier: String) -> PhotoEvaluation {
        PhotoEvaluation(
            assetLocalIdentifier: identifier,
            score: 80,
            awardTitle: "賞",
            comment: "講評",
            // 2026-01-01 00:00 UTC
            evaluatedAt: Date(timeIntervalSince1970: 1_767_225_600),
            // 評価の時刻の 1 日前 (撮った日時は評価の時刻より前)
            capturedAt: Date(timeIntervalSince1970: 1_767_225_600 - 86_400)
        )
    }

    /// PCC を呼ばずに保存した見本の評価は、同じ写真・同じ番号でも PCC を呼ぶ測り方からは読めない (読めると、保存済みとみなして PCC を呼ばずに開いてしまう)
    @Test func evaluationsSavedWithoutPCCAreNotReadWhenCallingPCC() async throws {
        defer { try? FileManager.default.removeItem(at: recapOpeningMeasurementStoresDirectory.appending(path: String(generation), directoryHint: .isDirectory)) }
        try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: true, skipsPCC: true).add(evaluation: evaluation(identifier: "p0"), year: 2026)

        #expect(try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: true, skipsPCC: false).load(year: 2026).evaluations.isEmpty)
        #expect(try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: false, skipsPCC: true).load(year: 2026).evaluations.isEmpty)
        #expect(
            try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: true, skipsPCC: true).load(year: 2026).evaluations.map(\.assetLocalIdentifier)
                == ["p0"]
        )
    }
}
