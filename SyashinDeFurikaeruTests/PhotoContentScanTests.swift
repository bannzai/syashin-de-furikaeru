import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// 同時に動いている数の最大を数える。並べて動かす処理のテスト (このファイルと RecapPagesTests) で、上限を超えていないかを見るため
nonisolated final class ConcurrencyCounter: Sendable {
    /// 今動いている数と、これまでの最大
    private let state = Mutex<(running: Int, maximum: Int)>((0, 0))

    /// 1 つ動き始めた
    func enter() {
        state.withLock { state in
            state.running += 1
            state.maximum = max(state.maximum, state.running)
        }
    }

    /// 1 つ終えた
    func leave() {
        state.withLock { $0.running -= 1 }
    }

    /// これまでに同時に動いた数の最大
    var maximum: Int {
        state.withLock { $0.maximum }
    }
}

/// 呼ばれた識別子を呼ばれた順に覚える
private nonisolated final class CallRecorder: Sendable {
    /// 呼ばれた識別子
    private let calls = Mutex<[String]>([])

    /// assetLocalIdentifier で呼ばれた
    func record(assetLocalIdentifier: String) {
        calls.withLock { $0.append(assetLocalIdentifier) }
    }

    /// 呼ばれた識別子の一覧
    var recorded: [String] {
        calls.withLock { $0 }
    }
}

/// 写真の中身を見る処理 (concurrentlyMapped・loadPhotoContentAnalyses・loadRecapCandidates・PhotoMemory・見本の中身) のテスト
struct PhotoContentScanTests {
    /// 読んだ画像を覚える PhotoMemory は、同じ写真を同じ大きさで頼まれた 2 回目は読まずに覚えた画像を返す。大きさか写真が違えば読む (PCC に渡した画像をページの写真に使い回すため。issue #66)
    @Test func imageMemoryReusesImageOfSameSize() async throws {
        let memory = PhotoMemory<CGImage>()
        let recorder = CallRecorder()
        let load: @Sendable (String, Int) async throws -> CGImage = { assetLocalIdentifier, longEdgePixels in
            recorder.record(assetLocalIdentifier: "\(longEdgePixels)/\(assetLocalIdentifier)")
            return try sampleImage(sampleIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels)
        }
        for (assetLocalIdentifier, longEdgePixels) in [("a", 8), ("a", 8), ("a", 4), ("b", 8), ("b", 8)] {
            #expect(try await memory.value(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: longEdgePixels, load: load).width == longEdgePixels)
        }
        #expect(recorder.recorded == ["8/a", "4/a", "8/b"])
    }

    /// PhotoMemory に違う写真を同時に頼むと、load が同時に動く (load が actor の中で動くと、画像の縮小と Vision の計算が 1 枚ずつになり、同時に調べる数を上げても速くならないため)。
    /// load は await で止まらずに待つ (usleep)。await で止まる load は、actor の中で動いていても止まっている間に次の load が始まり、1 枚ずつになっていることを見分けられないため
    @Test func memoryRunsLoadsOfDifferentPhotosAtTheSameTime() async throws {
        let memory = PhotoMemory<Int>()
        let counter = ConcurrencyCounter()
        let load: @Sendable (String, Int) async throws -> Int = { _, longEdgePixels in
            counter.enter()
            // 50 ミリ秒: 4 つの load が始まるのを待つのに十分で、テストを長くしない見当
            usleep(50_000)
            counter.leave()
            return longEdgePixels
        }
        try await withThrowingTaskGroup(of: Int.self) { group in
            for assetLocalIdentifier in ["a", "b", "c", "d"] {
                group.addTask { try await memory.value(assetLocalIdentifier: assetLocalIdentifier, longEdgePixels: 8, load: load) }
            }
            for try await longEdgePixels in group {
                #expect(longEdgePixels == 8)
            }
        }
        #expect(counter.maximum > 1)
    }

    /// 結果は入力の順に並び、同時に動くのは上限まで。上限が 1 未満の時は 1 つずつ動く
    @Test(arguments: [(3, 3), (1, 1), (0, 1), (-2, 1)])
    func keepsOrderAndLimitsConcurrency(concurrentCount: Int, expectedMaximum: Int) async {
        let counter = ConcurrencyCounter()
        #expect(
            await concurrentlyMapped(inputs: Array(0..<12), concurrentCount: concurrentCount) { input in
                counter.enter()
                // 12 - input: 後の入力ほど早く終わらせ、終わった順ではなく入力の順に並ぶことを確かめるため
                try? await Task.sleep(for: .milliseconds(12 - input))
                counter.leave()
                return input * 10
            } == (0..<12).map { $0 * 10 }
        )
        #expect(counter.maximum == expectedMaximum)
    }

    /// 空の入力には空を返す
    @Test func returnsEmptyForNoInputs() async {
        #expect(await concurrentlyMapped(inputs: [Int](), concurrentCount: 4) { $0 }.isEmpty)
    }

    /// 動かしている途中で取り消された後は、まだ始めていない入力を始めない (取り消された時点で動かしていた入力の結果だけを返す)
    @Test func stopsStartingAfterCancellationWhileRunning() async {
        let recorder = CallRecorder()
        let task = Task {
            await concurrentlyMapped(inputs: (0..<100).map(String.init), concurrentCount: 1) { input in
                recorder.record(assetLocalIdentifier: input)
                // 取り消されるまで終わらない (取り消しは task group の子にも届く)
                try? await Task.sleep(for: .seconds(60))
                return input
            }
        }
        while recorder.recorded.isEmpty {
            await Task.yield()
        }
        task.cancel()
        #expect(await task.value == ["0"])
        #expect(recorder.recorded == ["0"])
    }

    /// 呼ぶ前に取り消されていた時は、入力を 1 つも始めない
    @Test func stopsStartingAfterCancellation() async {
        let recorder = CallRecorder()
        #expect(
            await Task {
                // 呼ぶ前に自分を取り消し、1 つも始めないことを確かめる
                withUnsafeCurrentTask { $0?.cancel() }
                return await concurrentlyMapped(inputs: (0..<100).map(String.init), concurrentCount: 1) { input in
                    recorder.record(assetLocalIdentifier: input)
                    return input
                }
            }.value.isEmpty
        )
        #expect(recorder.recorded.isEmpty)
    }

    /// 見られなかった写真 (nil) は入れず、見られた写真の結果を識別子ごとに返す
    @Test func analysesLeaveOutFailures() async {
        let found = PhotoContentAnalysis(overallScore: 0.5, isUtility: false, featurePrint: [1])
        #expect(await loadPhotoContentAnalyses(assetLocalIdentifiers: ["ok", "broken"], concurrentCount: 2) { $0 == "ok" ? found : nil } == ["ok": found])
    }

    /// 写真の中身を覚える PhotoMemory は、覚えた結果を load を呼ばずに返し、見られなかった (load が投げた) 結果は覚えずに次に見直す。長辺が違えば別に見る
    @Test func memoryReusesOnlySuccessfulAnalyses() async {
        let memory = PhotoMemory<PhotoContentAnalysis>()
        let recorder = CallRecorder()
        let found = PhotoContentAnalysis(overallScore: 0.5, isUtility: false, featurePrint: [1])
        let load: @Sendable (String, Int) async throws -> PhotoContentAnalysis = { assetLocalIdentifier, longEdgePixels in
            recorder.record(assetLocalIdentifier: "\(assetLocalIdentifier)@\(longEdgePixels)")
            guard assetLocalIdentifier == "ok" else { throw CancellationError() }
            return found
        }
        #expect((try? await memory.value(assetLocalIdentifier: "ok", longEdgePixels: 512, load: load)) == found)
        #expect((try? await memory.value(assetLocalIdentifier: "ok", longEdgePixels: 512, load: load)) == found)
        #expect((try? await memory.value(assetLocalIdentifier: "ok", longEdgePixels: 256, load: load)) == found)
        await #expect(throws: CancellationError.self) { try await memory.value(assetLocalIdentifier: "broken", longEdgePixels: 512, load: load) }
        await #expect(throws: CancellationError.self) { try await memory.value(assetLocalIdentifier: "broken", longEdgePixels: 512, load: load) }
        #expect(recorder.recorded == ["ok@512", "ok@256", "broken@512", "broken@512"])
    }

    /// loadRecapCandidates は中身を見る写真だけを tuning の長辺で見て、selectCandidates と同じ候補を返し、記録先に 2 つの段を記録する
    @Test func loadsCandidatesFromScannedPhotos() async {
        let photos = (0..<30).map { index in
            LibraryPhoto(
                localIdentifier: "p\(index)",
                creationDate: tokyoCalendar.date(from: DateComponents(year: 2026, month: 1 + index % 3, day: 1 + index, hour: 12))!,
                isFavorite: false,
                isScreenshot: false
            )
        }
        var tuning = RecapTuning.standard
        tuning.contentScanPhotoLimit = 9
        tuning.contentScanLongEdgePixels = 64
        let recorder = CallRecorder()
        let timing = RecapTimingRecorder()
        timing.start()
        let candidates = await loadRecapCandidates(
            photos: photos, year: 2026, calendar: tokyoCalendar, tuning: tuning,
            analyze: { assetLocalIdentifier, longEdgePixels in
                recorder.record(assetLocalIdentifier: "\(assetLocalIdentifier)@\(longEdgePixels)")
                return PhotoContentAnalysis(overallScore: Double(assetLocalIdentifier.dropFirst()) ?? 0, isUtility: false, featurePrint: [Float(assetLocalIdentifier.dropFirst()) ?? 0])
            }, recorder: timing)
        let scanned = contentScanPhotoAssetLocalIdentifiers(photos: photos, tuning: tuning, year: 2026, calendar: tokyoCalendar)
        #expect(scanned.count == 9)
        #expect(Set(recorder.recorded) == Set(scanned.map { "\($0)@64" }))
        #expect(
            candidates
                == selectCandidates(
                    photos: photos,
                    analyses: Dictionary(
                        uniqueKeysWithValues: scanned.map { ($0, PhotoContentAnalysis(overallScore: Double($0.dropFirst())!, isUtility: false, featurePrint: [Float($0.dropFirst())!])) }
                    ),
                    tuning: tuning,
                    year: 2026,
                    calendar: tokyoCalendar
                )
        )
        #expect(timing.snapshot.intervals.map(\.stage) == [.contentScan, .candidateSelection])
    }

    /// 見本の中身は、同じ見本の写真を割り当てた写真どうしが似た写真 (距離 0) になり、違う見本の写真どうしは似ていない。見本の形でない識別子は nil
    @Test func sampleAnalysisGroupsBySamplePhoto() throws {
        let monthlyCounts = sampleRecapMonthlyPhotoCounts
        let first = try #require(sampleRecapPhotoContentAnalysis(assetLocalIdentifier: "sample-8-0", monthlyCounts: monthlyCounts, photoKindCount: 17))
        // 8 月の 1 枚目と 2 枚目は同じ区間 (同じ見本の写真)、最後の 1 枚は別の区間 (別の見本の写真)
        #expect(
            featurePrintDistance(
                first: first.featurePrint,
                second: try #require(sampleRecapPhotoContentAnalysis(assetLocalIdentifier: "sample-8-1", monthlyCounts: monthlyCounts, photoKindCount: 17)).featurePrint
            ) == 0
        )
        #expect(
            featurePrintDistance(
                first: first.featurePrint,
                second: try #require(sampleRecapPhotoContentAnalysis(assetLocalIdentifier: "sample-8-\(monthlyCounts[7] - 1)", monthlyCounts: monthlyCounts, photoKindCount: 17)).featurePrint
            ) >= RecapTuning.standard.similarPhotoDistance
        )
        #expect(sampleRecapPhotoContentAnalysis(assetLocalIdentifier: "photo-1", monthlyCounts: monthlyCounts, photoKindCount: 17) == nil)
        #expect(sampleRecapPhotoContentAnalysis(assetLocalIdentifier: "sample-8-0", monthlyCounts: monthlyCounts, photoKindCount: 0) == nil)
    }
}
