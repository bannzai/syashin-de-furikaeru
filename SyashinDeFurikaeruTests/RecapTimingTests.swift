import Testing

@testable import SyashinDeFurikaeru

/// 開くまでの段ごとの時刻の集計 (recapStageTimings(intervals:)) と記録 (RecapTimingRecorder) のテスト
struct RecapTimingTests {
    /// 重ならない区間は実時間も合計も区間の長さの和になり、段の宣言の順に並ぶ
    @Test func sumsSeparateIntervalsInStageOrder() {
        #expect(
            recapStageTimings(intervals: [
                RecapStageInterval(stage: .pccResponse, startSeconds: 2, endSeconds: 5),
                RecapStageInterval(stage: .photoList, startSeconds: 0, endSeconds: 1),
                RecapStageInterval(stage: .pccResponse, startSeconds: 6, endSeconds: 7),
            ]) == [
                RecapStageTiming(stage: .photoList, wallSeconds: 1, totalSeconds: 1, count: 1, firstStartSeconds: 0, lastEndSeconds: 1),
                RecapStageTiming(stage: .pccResponse, wallSeconds: 4, totalSeconds: 4, count: 2, firstStartSeconds: 2, lastEndSeconds: 7),
            ]
        )
    }

    /// 並べて進めた区間は、重なった時間を実時間に 1 回だけ数え、合計には全部を数える。中に収まる区間と、端が接する区間も重なりとして扱う
    @Test func countsOverlappingIntervalsOnceInWallTime() {
        #expect(
            recapStageTimings(intervals: [
                RecapStageInterval(stage: .candidateImages, startSeconds: 1, endSeconds: 4),
                RecapStageInterval(stage: .candidateImages, startSeconds: 2, endSeconds: 3),
                RecapStageInterval(stage: .candidateImages, startSeconds: 3, endSeconds: 6),
                RecapStageInterval(stage: .candidateImages, startSeconds: 6, endSeconds: 7),
                RecapStageInterval(stage: .candidateImages, startSeconds: 9, endSeconds: 10),
            ]) == [
                RecapStageTiming(stage: .candidateImages, wallSeconds: 7, totalSeconds: 9, count: 5, firstStartSeconds: 1, lastEndSeconds: 10)
            ]
        )
    }

    /// 区間が無い時は何も返さない
    @Test func returnsNothingWithoutIntervals() {
        #expect(recapStageTimings(intervals: []).isEmpty)
    }

    /// start の後の measure は段の処理を記録し、markOpened で開くまでの秒数が入る。もう一度 start すると前の記録を消す
    @Test func recordsAfterStartAndResetsOnRestart() async throws {
        let recorder = RecapTimingRecorder()
        recorder.start()
        #expect(await recorder.measure(stage: .places) { 42 } == 42)
        #expect(recorder.snapshot.openSeconds == nil)
        recorder.markOpened()
        let opened = recorder.snapshot
        #expect(opened.intervals.map(\.stage) == [.places])
        #expect(try #require(opened.openSeconds) >= opened.intervals[0].endSeconds)

        recorder.start()
        #expect(recorder.snapshot.intervals.isEmpty)
        #expect(recorder.snapshot.openSeconds == nil)
    }

    /// markWaitingShown は、その回で最初に待つ間の画面が出た時刻だけを記録し、もう一度 start すると消える
    @Test func recordsFirstWaitingShownUntilRestart() throws {
        let recorder = RecapTimingRecorder()
        recorder.start()
        #expect(recorder.snapshot.waitingSeconds == nil)
        recorder.markWaitingShown()
        let first = try #require(recorder.snapshot.waitingSeconds)
        recorder.markWaitingShown()
        #expect(recorder.snapshot.waitingSeconds == first)
        recorder.start()
        #expect(recorder.snapshot.waitingSeconds == nil)
    }

    /// markWaitingPhotoAdded は、start の後に写真を足した時刻を足した順にすべて記録し、start の前は記録せず、もう一度 start すると消える
    @Test func recordsWaitingPhotosUntilRestart() {
        let recorder = RecapTimingRecorder()
        recorder.markWaitingPhotoAdded()
        #expect(recorder.snapshot.waitingPhotoSeconds.isEmpty)
        recorder.start()
        recorder.markWaitingPhotoAdded()
        recorder.markWaitingPhotoAdded()
        let seconds = recorder.snapshot.waitingPhotoSeconds
        #expect(seconds.count == 2)
        #expect(seconds.allSatisfy { $0 >= 0 })
        #expect(seconds == seconds.sorted())
        recorder.start()
        #expect(recorder.snapshot.waitingPhotoSeconds.isEmpty)
    }

    /// start の前の measure (顔を調べる処理でない段) と markOpened は記録しない
    @Test func ignoresBeforeStart() async {
        let recorder = RecapTimingRecorder()
        await recorder.measure(stage: .places) {}
        recorder.markOpened()
        #expect(recorder.snapshot.intervals.isEmpty)
        #expect(recorder.snapshot.openSeconds == nil)
    }

    /// operation がエラーを投げた時も段の処理を記録し、エラーを投げ直す
    @Test func recordsWhenOperationThrows() async {
        /// operation が投げるエラー
        struct Failure: Error {}
        let recorder = RecapTimingRecorder()
        recorder.start()
        await #expect(throws: Failure.self) {
            try await recorder.measure(stage: .candidateImages) { throw Failure() }
        }
        #expect(recorder.snapshot.intervals.map(\.stage) == [.candidateImages])
    }

    /// recorder が無い時は記録せずに operation の結果を返す
    @Test func measuredWithoutRecorderReturnsValue() async {
        #expect(await measured(recorder: nil, stage: .photoList) { "value" } == "value")
    }

    /// 処理の途中で押し直した (start を呼び直した) 時、前の回の処理は次の回の記録に入らない。押し直した後に始めた処理は入る
    @Test func dropsIntervalOfOperationStartedBeforeRestart() async {
        let recorder = RecapTimingRecorder()
        recorder.start()
        await recorder.measure(stage: .pagePhotos) { recorder.start() }
        await recorder.measure(stage: .places) {}
        #expect(recorder.snapshot.intervals.map(\.stage) == [.places])
    }

    /// 顔を調べる処理の段は、start の前に始めた処理も、処理の途中で start を呼び直した処理も faceScanIntervals に残し (押す前から顔を調べるため)、snapshot には入れない。
    /// 起点は記録先を作った時刻で、start を呼んでも消えない
    @Test func keepsFaceScanStagesAcrossStart() async {
        let recorder = RecapTimingRecorder()
        await recorder.measure(stage: .faceImage) {}
        await recorder.measure(stage: .people) { recorder.start() }
        await recorder.measure(stage: .faceFeatures) {}
        recorder.start()
        #expect(recorder.faceScanIntervals.map(\.stage) == [.faceImage, .people, .faceFeatures])
        #expect(recorder.faceScanIntervals.allSatisfy { $0.startSeconds >= 0 && $0.endSeconds >= $0.startSeconds })
        #expect(recorder.snapshot.intervals.isEmpty)
    }
}
