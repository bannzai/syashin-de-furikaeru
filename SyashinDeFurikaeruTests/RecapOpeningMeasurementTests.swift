import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 開発者メニューの「開くまでの時間を測る」の保存先 (recapOpeningMeasurementStore(generation:usesPhotoLibrary:skipsPCC:))・保存先を消す処理 (resetRecapOpeningMeasurementStores)・入力の差し替え (recapOpeningMeasurementSources) のテスト。
/// 保存先を消す処理は測るための保存先をすべて消すため、ほかのテストの保存と混ざらないよう 1 つずつ動かす
@Suite(.serialized)
struct RecapOpeningMeasurementTests {
    /// 次のテストに渡す保存先の番号。開発者メニューで測った評価の番号と重ならないよう、使われない大きさの乱数から始める
    private static let nextGeneration = Mutex(Int.random(in: 1_000_000_000...1_500_000_000))
    /// このテストだけが使う保存先の番号。中身を見た結果の置き場は今より古い番号では入れ替わらないため、前に動いたテストの番号 (+ 1 まで使う) より大きくする
    private let generation = RecapOpeningMeasurementTests.nextGeneration.withLock {
        $0 += 2
        return $0
    }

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

    /// PCC を呼ばずに保存した見本の評価は、同じ番号でも PCC を呼ぶ測り方と写真の選択が違う測り方からは読めない (読めると、保存済みとみなして PCC を呼ばずに開いてしまう)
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

    /// 「測った評価を消す」は、どの組の評価も消して次の番号を返す。消した後は前の番号でも評価が残っていない
    @Test func resetDeletesEvaluationsOfEverySettingAndReturnsNextGeneration() async throws {
        defer { try? FileManager.default.removeItem(at: recapOpeningMeasurementStoresDirectory) }
        try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: true, skipsPCC: true).add(evaluation: evaluation(identifier: "p0"), year: 2026)
        try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: false, skipsPCC: false).add(evaluation: evaluation(identifier: "p1"), year: 2026)

        #expect(resetRecapOpeningMeasurementStores(generation: generation) == generation + 1)
        #expect(try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: true, skipsPCC: true).load(year: 2026).evaluations.isEmpty)
        #expect(try await recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: false, skipsPCC: false).load(year: 2026).evaluations.isEmpty)
    }

    /// 消すものが無い時も、次の番号を返す
    @Test func resetReturnsNextGenerationWithoutDirectory() {
        _ = resetRecapOpeningMeasurementStores(generation: generation)
        #expect(resetRecapOpeningMeasurementStores(generation: generation) == generation + 1)
    }

    /// PCC を呼ばない時は、PCC を「使える」と判定し、評価と 1 年のひとことに見本を返す。保存先は測るための保存先で、本物の評価の保存先ではない
    @Test(arguments: [true, false])
    func skippingPCCReturnsSampleEvaluations(usesPhotoLibrary: Bool) async throws {
        let sources = recapOpeningMeasurementSources(usesPhotoLibrary: usesPhotoLibrary, skipsPCC: true, generation: generation, timingRecorder: RecapTimingRecorder())
        let image = try #require(
            CGContext(
                data: nil,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?
            .makeImage()
        )

        #expect(sources.unavailableReason() == nil)
        #expect(try await sources.generate(image, "") == sampleRecapEvaluationContent(order: 0))
        #expect(try await sources.generate(image, "") == sampleRecapEvaluationContent(order: 1))
        #expect(try await sources.generateYearComment("", "") == sampleRecapYearComment)
        #expect(
            await sources.store.directory
                == recapOpeningMeasurementStore(generation: generation, usesPhotoLibrary: usesPhotoLibrary, skipsPCC: true).directory
        )
        #expect(await sources.store.directory != YearEvaluationsStore.applicationSupport().directory)
    }

    /// 中身を見た結果と見つけた顔の置き場は、同じ番号では同じものを使い回し、「測った評価を消す」で番号が変わったら新しくする (前の測定で求めた結果を使わず、中身を見る段と顔を調べる段から測り直すため)
    @Test func memoriesAreRenewedWhenGenerationChanges() async throws {
        let memories = recapOpeningMeasurementMemories(generation: generation)
        _ = try await memories.photoContentAnalyses.value(assetLocalIdentifier: "p0", longEdgePixels: 512) { _, _ in
            PhotoContentAnalysis(overallScore: 1, isUtility: false, featurePrint: [1])
        }
        await memories.faces.prepare(photos: [measuredPhoto], version: currentPhotoFacesVersion(faceGateLongEdgePixels: 0))
        _ = try await memories.faces.faces(assetLocalIdentifier: "p0") { _ in [] }
        #expect(isSameMemories(memories: recapOpeningMeasurementMemories(generation: generation), otherMemories: memories))
        let renewed = recapOpeningMeasurementMemories(generation: generation + 1)
        #expect(renewed.photoContentAnalyses !== memories.photoContentAnalyses)
        #expect(renewed.faces !== memories.faces)
        let analysisLoads = Mutex(0)
        _ = try await renewed.photoContentAnalyses.value(assetLocalIdentifier: "p0", longEdgePixels: 512) { _, _ in
            analysisLoads.withLock { $0 += 1 }
            return PhotoContentAnalysis(overallScore: 2, isUtility: false, featurePrint: [2])
        }
        #expect(analysisLoads.withLock { $0 } == 1)
        let faceLoads = Mutex(0)
        await renewed.faces.prepare(photos: [measuredPhoto], version: currentPhotoFacesVersion(faceGateLongEdgePixels: 0))
        _ = try await renewed.faces.faces(assetLocalIdentifier: "p0") { _ in
            faceLoads.withLock { $0 += 1 }
            return []
        }
        #expect(faceLoads.withLock { $0 } == 1)
    }

    /// memories と otherMemories が、中身を見た結果と見つけた顔のどちらも同じ置き場を指しているか
    /// 置き場の組に覚えさせる写真 p0
    private nonisolated var measuredPhoto: LibraryPhoto {
        LibraryPhoto(localIdentifier: "p0", creationDate: Date(timeIntervalSince1970: 0), isFavorite: false, isScreenshot: false)
    }

    private nonisolated func isSameMemories(memories: RecapOpeningMeasurementMemories, otherMemories: RecapOpeningMeasurementMemories) -> Bool {
        memories.photoContentAnalyses === otherMemories.photoContentAnalyses && memories.faces === otherMemories.faces
    }

    /// 消す前の番号 (今より古い番号) で頼まれた時は、今の置き場の組を入れ替えず、今の組とも違う組を返す (消す前に始めた処理が、測り直した回の置き場を作り直さないため)
    @Test func olderGenerationDoesNotReplaceCurrentMemories() {
        let current = recapOpeningMeasurementMemories(generation: generation + 1)
        #expect(recapOpeningMeasurementMemories(generation: generation).faces !== current.faces)
        #expect(isSameMemories(memories: recapOpeningMeasurementMemories(generation: generation + 1), otherMemories: current))
    }
}
