import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 振り返りの曲を鳴らす見本。音を出さず、呼ばれた操作を順に記録する
private final class RecordingRecapMusicPlayer: RecapMusicPlaying {
    /// 呼ばれた操作
    nonisolated enum Operation: Equatable, Sendable {
        /// play(volume:) が volume で呼ばれた
        case play(volume: Double)
        /// pause() が呼ばれた
        case pause
        /// stop() が呼ばれた
        case stop
    }

    /// 呼ばれた操作を呼ばれた順に並べたもの
    private(set) var operations: [Operation] = []

    /// play(volume:) が呼ばれたことを記録する
    func play(volume: Double) {
        operations.append(.play(volume: volume))
    }

    /// pause() が呼ばれたことを記録する
    func pause() {
        operations.append(.pause)
    }

    /// stop() が呼ばれたことを記録する
    func stop() {
        operations.append(.stop)
    }
}

/// 見せ始めた時刻
private let startDate = Date(timeIntervalSinceReferenceDate: 1_000_000)

/// 振り返りの曲を、画面の開閉・設定の「音楽」・ページの進み方の時計 (RecapPlaybackClock) の一時停止に合わせて鳴らす処理 (updateRecapMusic) のテスト。
/// 振り返りの画面 (RecapPlayerView) が呼ぶのと同じ順に、本物の時計を止めた・動かし直した状態を渡す
struct RecapMusicTests {
    /// 曲を鳴らす見本
    private let music = RecordingRecapMusicPlayer()

    /// 振り返りの画面が開いた時・時計が止まった時と動き出した時・閉じた時に呼ぶのと同じ形で updateRecapMusic を呼ぶ
    private func update(clock: RecapPlaybackClock, isRecapShowing: Bool, isMusicEnabled: Bool = true, volume: Double = RecapTuning.standard.musicVolume) {
        updateRecapMusic(music: music, isMusicEnabled: isMusicEnabled, isRecapShowing: isRecapShowing, isPaused: clock.isPaused, volume: volume)
    }

    @Test func opensWithMusicAtTuningVolume() {
        update(clock: RecapPlaybackClock(pageCount: 3, startDate: startDate), isRecapShowing: true)
        #expect(music.operations == [.play(volume: RecapTuning.standard.musicVolume)])
    }

    @Test func closingStopsMusic() {
        let clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        update(clock: clock, isRecapShowing: false)
        #expect(music.operations == [.play(volume: RecapTuning.standard.musicVolume), .stop])
    }

    /// 長押し・アプリが裏に回った時と同じく時計を止めると曲も止まり、時計を動かし直すと曲も続きから鳴る
    @Test func followsClockPauseAndResume() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        clock.pause(now: startDate.addingTimeInterval(2))
        update(clock: clock, isRecapShowing: true)
        clock.resume(now: startDate.addingTimeInterval(5))
        update(clock: clock, isRecapShowing: true)
        #expect(music.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 止めたまま閉じた時は、続きからではなく頭に戻して止める
    @Test func closingWhilePausedStopsMusic() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        clock.pause(now: startDate)
        update(clock: clock, isRecapShowing: false)
        #expect(music.operations == [.stop])
    }

    /// 設定の「音楽」を切っている時は、開いても時計を動かし直しても鳴らさない
    @Test func musicDisabledNeverPlays() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        clock.pause(now: startDate.addingTimeInterval(1))
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        clock.resume(now: startDate.addingTimeInterval(2))
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        #expect(!music.operations.contains { if case .play = $0 { true } else { false } })
    }

    /// 開発者メニューで 0〜1 の外の音量を入れても、鳴らす大きさは 0〜1 に収める
    @Test(arguments: [(-0.5, 0.0), (0.0, 0.0), (0.4, 0.4), (1.0, 1.0), (3.0, 1.0)])
    func clampsVolumeIntoZeroToOne(volume: Double, expectedVolume: Double) {
        update(clock: RecapPlaybackClock(pageCount: 3, startDate: startDate), isRecapShowing: true, volume: volume)
        #expect(music.operations == [.play(volume: expectedVolume)])
    }

    /// 設定の「音楽」は、一度も変えていない時は入
    @Test func musicIsEnabledByDefault() {
        #expect(recapMusicEnabledByDefault)
    }

    /// 同梱した曲をアプリから読める
    @Test func bundledMusicFileExists() {
        #expect(Bundle.main.url(forResource: recapMusicResourceName, withExtension: "m4a") != nil)
    }
}
