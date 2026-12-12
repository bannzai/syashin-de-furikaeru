import AVFoundation
import Foundation
import SwiftUI
import Testing
import UIKit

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

/// テストから変えるアプリの前後の状態。ScenePhaseOverridingView が読み、中の画面の scenePhase に渡す
@Observable
private final class ScenePhaseSource {
    /// 中の画面に渡す前後の状態。既定の .active は、画面を出した直後のアプリが前に出ている状態に合わせる
    var scenePhase: ScenePhase = .active
}

/// content の scenePhase を scenePhaseSource の値に差し替えて出す画面。simulator のアプリを本当に裏へ回さずに、画面の scenePhase の配線を確かめるため
private struct ScenePhaseOverridingView<Content: View>: View {
    /// 差し替える前後の状態
    let scenePhaseSource: ScenePhaseSource
    /// 中に出す画面
    let content: Content

    /// content に、scenePhase を scenePhaseSource の今の値に差し替えた環境を渡して出す
    var body: some View {
        content.environment(\.scenePhase, scenePhaseSource.scenePhase)
    }
}

/// 振り返りの曲を、画面の開閉・設定の「音楽」・アプリが前に出ているかに合わせて鳴らす処理 (updateRecapMusic) のテスト。
/// 振り返りの画面 (RecapPlayerView) と同じく、開いた時と閉じた時と、本物の時計の isSceneInactive が変わった時 (onChange) にだけ呼ぶ。
/// 指・長押し・シートでは時計だけが止まり、曲を鳴らすものは一度も呼ばれない (issue #87 の owner の指定「通してBGMを流す」)。
/// 順に流す: 画面を出すテストが、設定の「音楽」を保存する同じ UserDefaults のキーを書き換えるため
@Suite(.serialized)
struct RecapMusicTests {
    /// 曲を鳴らす見本
    private let musicPlayer = RecordingRecapMusicPlayer()

    /// 振り返りの画面が開いた時・閉じた時に呼ぶのと同じ形で updateRecapMusic を呼ぶ。
    /// isMusicEnabled の既定 true は設定の「音楽」を一度も変えていない時の値 (recapMusicEnabledByDefault)、volume の既定は調整する値の標準の音量で、どちらも利用者が何も変えていない時に合わせる
    private func update(clock: RecapPlaybackClock, isRecapShowing: Bool, isMusicEnabled: Bool = true, volume: Double = RecapTuning.standard.musicVolume) {
        updateRecapMusic(musicPlayer: musicPlayer, isMusicEnabled: isMusicEnabled, isRecapShowing: isRecapShowing, isSceneInactive: clock.isSceneInactive, volume: volume)
    }

    /// clock を operation で変え、振り返りの画面の onChange(of: clock.isSceneInactive) と同じく、isSceneInactive が変わった時だけ updateRecapMusic を呼ぶ。
    /// isMusicEnabled の既定 true は update と同じく、設定の「音楽」を一度も変えていない時の値 (recapMusicEnabledByDefault) に合わせる
    private func change(clock: inout RecapPlaybackClock, isMusicEnabled: Bool = true, operation: (inout RecapPlaybackClock) -> Void) {
        let wasSceneInactive = clock.isSceneInactive
        operation(&clock)
        guard clock.isSceneInactive != wasSceneInactive else { return }
        update(clock: clock, isRecapShowing: true, isMusicEnabled: isMusicEnabled)
    }

    /// 開いた時は、調整する値の音量で鳴らす
    @Test func opensWithMusicAtTuningVolume() {
        update(clock: RecapPlaybackClock(pageCount: 3, startDate: startDate), isRecapShowing: true)
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 鳴らしている時に閉じると、頭に戻して止める
    @Test func closingStopsMusic() {
        let clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        update(clock: clock, isRecapShowing: false)
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .stop])
    }

    /// タップでページを送る・長押しで止めてから離す間、曲を鳴らすものは一度も呼ばれず、開いた時のまま鳴り続ける
    @Test(arguments: [RecapTouchAction.showNextPage, .showPreviousPage, .none])
    func touchingKeepsMusicPlaying(action: RecapTouchAction) {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        change(clock: &clock) { $0.pause(reason: .touching, now: startDate.addingTimeInterval(2)) }
        #expect(clock.isPaused)
        change(clock: &clock) { $0.endTouch(action: action, now: startDate.addingTimeInterval(4), pageDurationSeconds: 3) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 指を置いて時計が止まっている時に updateRecapMusic を呼んでも、止めずに鳴らす (画面が別の理由で呼んだ時も、指の理由では止めない)
    @Test func touchingClockStillPlaysWhenUpdated() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        clock.pause(reason: .touching, now: startDate)
        update(clock: clock, isRecapShowing: true)
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 共有シート・12 選の入れ替えのシートを開いてから閉じるまで、曲を鳴らすものは一度も呼ばれず、鳴り続ける
    @Test(arguments: [RecapPlaybackPauseReason.sharing, .swappingYearHighlights])
    func sheetKeepsMusicPlaying(reason: RecapPlaybackPauseReason) {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        change(clock: &clock) { $0.pause(reason: reason, now: startDate.addingTimeInterval(2)) }
        #expect(clock.isPaused)
        change(clock: &clock) { $0.resume(reason: reason, now: startDate.addingTimeInterval(10)) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)])
    }

    /// アプリが裏に回ると今の所で止め、前に戻ると続きから鳴らす
    @Test func backgroundPausesAndForegroundResumes() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        change(clock: &clock) { $0.changeScene(isActive: false, now: startDate.addingTimeInterval(2)) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause])
        change(clock: &clock) { $0.changeScene(isActive: true, now: startDate.addingTimeInterval(5)) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 指を置いたまま裏に回っても止め、前に戻ると続きから鳴らす (指を離した通知が来なくても鳴り直す)
    @Test func backgroundWhileTouchingPausesAndForegroundResumes() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        change(clock: &clock) { $0.pause(reason: .touching, now: startDate.addingTimeInterval(1)) }
        change(clock: &clock) { $0.changeScene(isActive: false, now: startDate.addingTimeInterval(2)) }
        change(clock: &clock) { $0.changeScene(isActive: true, now: startDate.addingTimeInterval(5)) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)])
    }

    /// シートを開いたまま裏に回ると止め、前に戻るとシートが開いたままでも続きから鳴らし、シートを閉じても呼ばれない
    @Test func backgroundWhileSheetIsOpenPausesAndForegroundResumes() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        change(clock: &clock) { $0.pause(reason: .sharing, now: startDate.addingTimeInterval(1)) }
        change(clock: &clock) { $0.changeScene(isActive: false, now: startDate.addingTimeInterval(2)) }
        change(clock: &clock) { $0.changeScene(isActive: true, now: startDate.addingTimeInterval(5)) }
        #expect(clock.isPaused)
        change(clock: &clock) { $0.resume(reason: .sharing, now: startDate.addingTimeInterval(8)) }
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 裏に回って止めたまま閉じた時は、続きからではなく頭に戻して止める
    @Test func closingWhileInBackgroundStopsMusic() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        clock.changeScene(isActive: false, now: startDate)
        update(clock: clock, isRecapShowing: false)
        #expect(musicPlayer.operations == [.stop])
    }

    /// 設定の「音楽」を切っている時は、開いても裏から前に戻っても鳴らさない
    @Test func musicDisabledNeverPlays() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        change(clock: &clock, isMusicEnabled: false) { $0.changeScene(isActive: false, now: startDate.addingTimeInterval(1)) }
        change(clock: &clock, isMusicEnabled: false) { $0.changeScene(isActive: true, now: startDate.addingTimeInterval(2)) }
        #expect(!musicPlayer.operations.isEmpty)
        #expect(!musicPlayer.operations.contains { if case .play = $0 { true } else { false } })
    }

    /// 開発者メニューで 0〜1 の外の音量を入れても、鳴らす大きさは 0〜1 に収める
    @Test(arguments: [(-0.5, 0.0), (0.0, 0.0), (0.4, 0.4), (1.0, 1.0), (3.0, 1.0)])
    func clampsVolumeIntoZeroToOne(volume: Double, expectedVolume: Double) {
        update(clock: RecapPlaybackClock(pageCount: 3, startDate: startDate), isRecapShowing: true, volume: volume)
        #expect(musicPlayer.operations == [.play(volume: expectedVolume)])
    }

    /// 設定の「音楽」は、一度も変えていない時は入
    @Test func musicIsEnabledByDefault() {
        #expect(recapMusicEnabledByDefault)
    }

    /// 同梱した曲をアプリから読める
    @Test func bundledMusicFileExists() {
        #expect(Bundle.main.url(forResource: recapMusicResourceName, withExtension: "m4a") != nil)
    }

    /// 振り返りの画面を出すと調整する値の音量で鳴らし、画面を外すと頭に戻して止める (画面の onAppear・onDisappear から updateRecapMusic を呼ぶ配線の確認)
    @Test func recapPlayerViewPlaysWhileShownAndStopsWhenRemoved() async throws {
        // 設定の「音楽」を一度も変えていない状態にする (同じテストを何度流しても同じ状態から始める)
        UserDefaults.standard.removeObject(forKey: recapMusicEnabledUserDefaultsKey)
        let window = try showRecapPlayerView()
        try await waitUntil { musicPlayer.operations.contains(.play(volume: RecapTuning.standard.musicVolume)) }
        window.rootViewController = nil
        window.isHidden = true
        try await waitUntil { musicPlayer.operations.last == .stop }
    }

    /// 振り返りの画面を出したままアプリが裏に回ると今の所で止め、前に戻ると続きから鳴らす (画面の onChange(of: scenePhase) から時計を止め、onChange(of: clock.isSceneInactive) から updateRecapMusic を呼ぶ配線の確認)
    @Test func recapPlayerViewPausesInBackgroundAndResumesInForeground() async throws {
        UserDefaults.standard.removeObject(forKey: recapMusicEnabledUserDefaultsKey)
        let scenePhaseSource = ScenePhaseSource()
        let window = try showRecapPlayerView(scenePhaseSource: scenePhaseSource)
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)] }
        scenePhaseSource.scenePhase = .background
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause] }
        scenePhaseSource.scenePhase = .active
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)] }
        window.rootViewController = nil
        window.isHidden = true
    }

    /// 指を置いている間・シートを開いている間 (時計は止まっている) も、裏に回れば曲を止め、前に戻れば続きから鳴らす。
    /// 時計が止まっているか (isPaused) は裏に回っても true のまま変わらないため、画面が isPaused の変化を見て曲を操作する実装だとこのテストは落ちる
    @Test(arguments: [RecapPlaybackPauseReason.touching, .sharing, .swappingYearHighlights])
    func recapPlayerViewFollowsSceneWhilePaused(reason: RecapPlaybackPauseReason) async throws {
        UserDefaults.standard.removeObject(forKey: recapMusicEnabledUserDefaultsKey)
        let scenePhaseSource = ScenePhaseSource()
        let window = try showRecapPlayerView(scenePhaseSource: scenePhaseSource, initialPauseReasons: [reason])
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume)] }
        scenePhaseSource.scenePhase = .background
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause] }
        scenePhaseSource.scenePhase = .active
        try await waitUntil { musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)] }
        window.rootViewController = nil
        window.isHidden = true
    }

    /// 設定の「音楽」を切って保存してある時は、振り返りの画面を出しても鳴らさない (画面が保存した設定を読んで updateRecapMusic に渡す配線の確認)
    @Test func recapPlayerViewStaysSilentWhenMusicIsTurnedOff() async throws {
        UserDefaults.standard.set(false, forKey: recapMusicEnabledUserDefaultsKey)
        defer { UserDefaults.standard.removeObject(forKey: recapMusicEnabledUserDefaultsKey) }
        let window = try showRecapPlayerView()
        // 画面が出た時の updateRecapMusic は、音楽を切っているため stop を呼ぶ
        try await waitUntil { musicPlayer.operations.contains(.stop) }
        window.rootViewController = nil
        window.isHidden = true
        #expect(!musicPlayer.operations.contains { if case .play = $0 { true } else { false } })
    }

    /// 曲を鳴らす見本を渡した振り返りの画面を window に出し、その window を返す。
    /// scenePhaseSource を渡した時は、画面が読むアプリの前後の状態 (scenePhase) をその値に差し替える。nil の時は window の本物の状態のまま。
    /// initialPauseReasons は画面の時計を止めておく理由で、既定の [] は画面の既定 (動いている時計) に合わせる
    private func showRecapPlayerView(scenePhaseSource: ScenePhaseSource? = nil, initialPauseReasons: Set<RecapPlaybackPauseReason> = []) throws -> UIWindow {
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        let recapPlayerView = RecapPlayerView(
            pages: [PhotoCountPage(year: 2026, photoCount: 3_482)],
            year: 2026,
            tuning: .standard,
            musicPlayer: musicPlayer,
            initialPauseReasons: initialPauseReasons,
            onClose: {},
            onSelectYearHighlights: { _ in },
            loadSwapChoiceImage: { _ in nil }
        )
        if let scenePhaseSource {
            window.rootViewController = UIHostingController(rootView: ScenePhaseOverridingView(scenePhaseSource: scenePhaseSource, content: recapPlayerView))
        } else {
            window.rootViewController = UIHostingController(rootView: recapPlayerView)
        }
        window.makeKeyAndVisible()
        return window
    }

    /// condition が true になるまで 50 ミリ秒ごとに確かめて待つ。5 秒たっても true にならなければ失敗にする
    private func waitUntil(condition: () -> Bool) async throws {
        // 5 秒: 画面の出し入れが CI の simulator で反映されるのを待つ上限の見当 (反映はふつう 1 秒かからない)
        let deadline = Date.now.addingTimeInterval(5)
        while !condition() {
            #expect(Date.now < deadline, "5 秒待っても条件が成り立たなかった")
            guard Date.now < deadline else { return }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}

/// 同梱の曲を鳴らす本物 (BundledRecapMusicPlayer) のテスト。音が聞こえるかは確かめられないため、AVAudioPlayer の再生の位置・繰り返し・大きさと音の出し方の種類を読む。大きさは 0 で鳴らす
struct BundledRecapMusicPlayerTests {
    /// 最初に鳴らす時に同梱の曲を読み、止めるまで繰り返す設定と渡した大きさにし、音の出し方を .ambient にする
    @Test func firstPlayLoadsLoopingMusicWithAmbientSession() throws {
        let player = BundledRecapMusicPlayer()
        player.play(volume: 0)
        let audioPlayer = try #require(player.audioPlayer)
        #expect(audioPlayer.numberOfLoops == -1)
        #expect(audioPlayer.volume == 0)
        #expect(AVAudioSession.sharedInstance().category == .ambient)
        player.stop()
    }

    /// 一時停止すると鳴らしていない状態になり、もう一度鳴らしても同じ曲を読み直さない (続きから鳴らすのは AVAudioPlayer の pause の挙動。出典は BundledRecapMusicPlayer.pause のコメント)
    @Test func pauseThenPlayKeepsSameAudioPlayer() throws {
        let player = BundledRecapMusicPlayer()
        player.play(volume: 0)
        let audioPlayer = try #require(player.audioPlayer)
        player.pause()
        #expect(!audioPlayer.isPlaying)
        player.play(volume: 0)
        #expect(player.audioPlayer === audioPlayer)
        player.stop()
    }

    /// 止めると頭に戻り、再生していない状態になる
    @Test func stopRewindsToStart() throws {
        let player = BundledRecapMusicPlayer()
        player.play(volume: 0)
        let audioPlayer = try #require(player.audioPlayer)
        audioPlayer.currentTime = 30
        player.stop()
        #expect(audioPlayer.currentTime == 0)
        #expect(!audioPlayer.isPlaying)
    }

    /// 一度も鳴らしていない時に止める・一時停止しても、曲を読まない
    @Test func pauseAndStopBeforePlayDoNotLoadMusic() {
        let player = BundledRecapMusicPlayer()
        player.pause()
        player.stop()
        #expect(player.audioPlayer == nil)
    }
}
