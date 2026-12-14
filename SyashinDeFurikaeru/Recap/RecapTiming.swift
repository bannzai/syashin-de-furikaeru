import Foundation
import Synchronization

/// 「振り返りを見る」を押してから振り返りが開くまでの流れの段。開発者メニューの「開くまでの時間を測る」で段ごとの秒数を出す
nonisolated enum RecapStage: String, CaseIterable, Sendable {
    /// 写真へのアクセスの許可を求める (許可済みの時はダイアログを出さずに返る)
    case photoAccess
    /// 今年の写真の一覧を写真ライブラリから読み出す
    case photoList
    /// 候補を選ぶ (写真の中身を見る段を除く)
    case candidateSelection
    /// 候補を選ぶために、写真の中身を端末の中で見る
    case contentScan
    /// PCC に渡す候補の画像を読む
    case candidateImages
    /// PCC の応答 (写真の評価と 1 年のひとこと) を待つ
    case pccResponse
    /// ページに描く写真を読む
    case pagePhotos
    /// 行った場所の地名を求める
    case places
    /// 一緒に写った人を求める
    case people
    /// 顔の数値を求める大きさ (長辺 facePhotoLongEdgePixels) で写真を読む (写真 1 枚ごと)
    case faceImage
    /// 顔と目鼻の位置を見つける (写真 1 枚ごと)
    case faceLandmarks
    /// 見つけた顔の数値を求める (写真 1 枚ごと)
    case faceFeatures
    /// 保存してある評価を読み、評価せずに開くかを決める
    case savedEvaluations
    /// 開き終えた後に、評価していない候補が残っているかを決め直す (「残りも選んでから見る」を出すか。最初のページが出た後も裏で続く)
    case remainingCandidates

    /// 顔を調べる処理の段か (people と、写真 1 枚ごとの faceImage・faceLandmarks・faceFeatures)。
    /// 顔を調べる処理は「振り返りを見る」を押す前 (最初の画面が出た時) から進むため、押した時刻からではなく記録先を作った時刻から記録する
    var isFaceScan: Bool {
        switch self {
        case .people, .faceImage, .faceLandmarks, .faceFeatures: true
        case .photoAccess, .photoList, .candidateSelection, .contentScan, .candidateImages, .pccResponse, .pagePhotos, .places, .savedEvaluations, .remainingCandidates: false
        }
    }
}

/// 段の処理 1 回の始めと終わり。どちらも記録の起点からの秒数 (顔を調べる処理の段 (RecapStage.isFaceScan) は記録先を作った時刻、ほかの段は「振り返りを見る」を押した時刻が起点)
nonisolated struct RecapStageInterval: Equatable, Sendable {
    /// 処理の段
    let stage: RecapStage
    /// 始めた時刻 (起点からの秒数)
    let startSeconds: Double
    /// 終えた時刻 (起点からの秒数)
    let endSeconds: Double
}

/// 1 つの段の秒数の集計
nonisolated struct RecapStageTiming: Equatable, Sendable {
    /// 集計した段
    let stage: RecapStage
    /// 段の処理が動いていた実時間 (秒)。並べて進めた処理の重なった時間は 1 回だけ数える
    let wallSeconds: Double
    /// 段の処理 1 回ずつの秒数の合計。並べて進めた時は wallSeconds より大きくなる
    let totalSeconds: Double
    /// 段の処理を行った回数
    let count: Int
    /// 起点 (RecapStageInterval の起点) から段の処理を最初に始めるまでの秒数
    let firstStartSeconds: Double
    /// 起点から段の処理を最後に終えるまでの秒数
    let lastEndSeconds: Double
}

/// intervals を段ごとに集計し、RecapStage の宣言の順に返す。処理が 1 回も無かった段は返さない
nonisolated func recapStageTimings(intervals: [RecapStageInterval]) -> [RecapStageTiming] {
    RecapStage.allCases.compactMap { stage in
        let stageIntervals = intervals.filter { $0.stage == stage }.sorted { ($0.startSeconds, $0.endSeconds) < ($1.startSeconds, $1.endSeconds) }
        guard let first = stageIntervals.first else { return nil }
        // 始めた順に並べた区間を、重なった区間をつなげながら長さを足す
        var wallSeconds = 0.0
        var current = (start: first.startSeconds, end: first.endSeconds)
        for interval in stageIntervals.dropFirst() {
            if interval.startSeconds <= current.end {
                current.end = max(current.end, interval.endSeconds)
            } else {
                wallSeconds += current.end - current.start
                current = (interval.startSeconds, interval.endSeconds)
            }
        }
        wallSeconds += current.end - current.start
        return RecapStageTiming(
            stage: stage,
            wallSeconds: wallSeconds,
            totalSeconds: stageIntervals.reduce(0) { $0 + $1.endSeconds - $1.startSeconds },
            count: stageIntervals.count,
            firstStartSeconds: first.startSeconds,
            lastEndSeconds: stageIntervals.map(\.endSeconds).max() ?? first.endSeconds
        )
    }
}

/// 「振り返りを見る」を押してから振り返りが開くまでの、段ごとの処理の時刻を記録する。
/// 振り返りを作る流れの処理が別々のタスクから記録するため、Mutex で守る
nonisolated final class RecapTimingRecorder: Sendable {
    /// 時刻を測る時計 (端末が眠っている間も進む時計。待ち時間を測るため)
    private let clock = ContinuousClock()
    /// 押した時刻・待つ間の画面が出た時刻・最初のページが出た時刻・記録した段の処理・待つ間の画面に写真を足した時刻 (押してからの秒数、足した順)
    private let state = Mutex<
        (
            startedAt: ContinuousClock.Instant?, waitingShownAt: ContinuousClock.Instant?, openedAt: ContinuousClock.Instant?, intervals: [RecapStageInterval],
            waitingPhotoSeconds: [Double]
        )
    >(
        (nil, nil, nil, [], [])
    )

    /// 記録先を作った時刻 (顔を調べる処理の段の起点)
    private let createdAt = ContinuousClock.now

    /// 顔を調べる処理の段 (RecapStage.isFaceScan) の処理。createdAt からの秒数で、start では消さない (押す前に始めた分も残すため)
    private let faceScanIntervalsState = Mutex<[RecapStageInterval]>([])

    /// 顔を調べる処理の段の処理 (記録先を作ってからの秒数、終えた順)
    var faceScanIntervals: [RecapStageInterval] {
        faceScanIntervalsState.withLock { $0 }
    }

    /// 顔を調べる処理の最後の進み具合。顔を調べる処理は「振り返りを見る」を押す前 (この画面が出た時) から進むため、start では消さない
    private let peopleProgressState = Mutex<RecapPeopleProgress?>(nil)

    /// 「振り返りを見る」を押した時刻を今にし、前の記録を消す
    func start() {
        state.withLock { $0 = (clock.now, nil, nil, [], []) }
    }

    /// 顔を調べる処理の進み具合 progress を、最後の進み具合として記録する
    func recordPeopleProgress(progress: RecapPeopleProgress) {
        peopleProgressState.withLock { $0 = progress }
    }

    /// 顔を調べる処理の最後の進み具合。まだ 1 枚も調べ終えていない時は nil
    var peopleProgress: RecapPeopleProgress? {
        peopleProgressState.withLock { $0 }
    }

    /// 顔を調べる処理が最後に束ねた人ごとの写真の枚数 (写真の多い順)。peopleProgressState と同じ理由で start では消さない
    private let peoplePhotoCountsState = Mutex<[Int]?>(nil)

    /// 顔を調べる処理が束ねた人ごとの写真の枚数 photoCounts を、最後の結果として記録する (途中の結果も記録する)
    func recordPeople(photoCounts: [Int]) {
        peoplePhotoCountsState.withLock { $0 = photoCounts }
    }

    /// 顔を調べる処理が最後に束ねた人ごとの写真の枚数 (写真の多い順)。まだ 1 度も束ねていない時は nil
    var peoplePhotoCounts: [Int]? {
        peoplePhotoCountsState.withLock { $0 }
    }

    /// 待つ間の画面が出た時刻を今にする。この回で既に出た時は何もしない (最初に出た時刻を測るため)。start の前に書いた時刻は start が消し、押した時刻の無い間は snapshot に出ない
    func markWaitingShown() {
        state.withLock { state in
            guard state.waitingShownAt == nil else { return }
            state.waitingShownAt = clock.now
        }
    }

    /// 待つ間の画面に流す写真を 1 枚足した時刻を、押してからの秒数で記録する。押した時刻が無い時 (start を呼んでいない時) は何もしない
    func markWaitingPhotoAdded() {
        state.withLock { state in
            guard let startedAt = state.startedAt else { return }
            state.waitingPhotoSeconds.append((clock.now - startedAt) / .seconds(1))
        }
    }

    /// 振り返りの最初のページが出た時刻を今にする。押した時刻が無い時 (start を呼んでいない時) は何もしない
    func markOpened() {
        state.withLock { state in
            guard state.startedAt != nil else { return }
            state.openedAt = clock.now
        }
    }

    /// operation を実行し、始めと終わりの時刻を stage の処理 1 回として記録して、operation の結果を返す。
    /// 顔を調べる処理の段 (RecapStage.isFaceScan) は、押した時刻によらず faceScanIntervals に記録先を作ってからの秒数で記録する。
    /// ほかの段は押してからの秒数で snapshot に記録し、押した時刻が無い時と、operation の途中で start を呼び直した時 (前の回の処理が次の回を始めた後に終わった時) は記録しない
    /// (前の回の処理を次の回の記録に混ぜないため)。operation がエラーを投げた時も、終わりの時刻を記録してから投げ直す
    func measure<Value>(stage: RecapStage, operation: () async throws -> Value) async rethrows -> Value {
        let startedAtWhenBegan = state.withLock { $0.startedAt }
        let start = clock.now
        defer {
            let end = clock.now
            if stage.isFaceScan {
                faceScanIntervalsState.withLock {
                    $0.append(RecapStageInterval(stage: stage, startSeconds: (start - createdAt) / .seconds(1), endSeconds: (end - createdAt) / .seconds(1)))
                }
            } else {
                state.withLock { state in
                    guard let startedAt = state.startedAt, startedAt == startedAtWhenBegan else { return }
                    state.intervals.append(
                        RecapStageInterval(stage: stage, startSeconds: (start - startedAt) / .seconds(1), endSeconds: (end - startedAt) / .seconds(1))
                    )
                }
            }
        }
        return try await operation()
    }

    /// 押してから最初のページが出るまでの秒数 (まだ開いていない時は nil)、押してから待つ間の画面が出るまでの秒数 (出ていない時は nil)、記録した段 (顔を調べる処理の段を除く) の処理と、
    /// 待つ間の画面に写真を足した時刻 (押してからの秒数、足した順)
    var snapshot: (openSeconds: Double?, waitingSeconds: Double?, intervals: [RecapStageInterval], waitingPhotoSeconds: [Double]) {
        state.withLock { state in
            (
                state.startedAt.flatMap { startedAt in state.openedAt.map { ($0 - startedAt) / .seconds(1) } },
                state.startedAt.flatMap { startedAt in state.waitingShownAt.map { ($0 - startedAt) / .seconds(1) } },
                state.intervals,
                state.waitingPhotoSeconds
            )
        }
    }
}

/// recorder があれば operation を stage の処理 1 回として記録しながら実行し、無ければそのまま実行して、結果を返す
nonisolated func measured<Value>(recorder: RecapTimingRecorder?, stage: RecapStage, operation: () async throws -> Value) async rethrows -> Value {
    guard let recorder else { return try await operation() }
    return try await recorder.measure(stage: stage, operation: operation)
}
