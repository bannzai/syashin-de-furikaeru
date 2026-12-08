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

/// 振り返りの曲を、画面の開閉・設定の「音楽」・ページの進み方の時計 (RecapPlaybackClock) の一時停止に合わせて鳴らす処理 (updateRecapMusic) のテスト。
/// 振り返りの画面 (RecapPlayerView) が呼ぶのと同じ順に、本物の時計を止めた・動かし直した状態を渡す。
/// 順に流す: 画面を出すテストが、設定の「音楽」を保存する同じ UserDefaults のキーを書き換えるため
@Suite(.serialized)
struct RecapMusicTests {
    /// 曲を鳴らす見本
    private let musicPlayer = RecordingRecapMusicPlayer()

    /// 振り返りの画面が開いた時・時計が止まった時と動き出した時・閉じた時に呼ぶのと同じ形で updateRecapMusic を呼ぶ。
    /// isMusicEnabled の既定 true は設定の「音楽」を一度も変えていない時の値 (recapMusicEnabledByDefault)、volume の既定は調整する値の標準の音量で、どちらも利用者が何も変えていない時に合わせる
    private func update(clock: RecapPlaybackClock, isRecapShowing: Bool, isMusicEnabled: Bool = true, volume: Double = RecapTuning.standard.musicVolume) {
        updateRecapMusic(musicPlayer: musicPlayer, isMusicEnabled: isMusicEnabled, isRecapShowing: isRecapShowing, isPaused: clock.isPaused, volume: volume)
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

    /// 長押し・アプリが裏に回った時と同じく時計を止めると曲も止まり、時計を動かし直すと曲も続きから鳴る
    @Test func followsClockPauseAndResume() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true)
        clock.pause(reason: .touching, now: startDate.addingTimeInterval(2))
        update(clock: clock, isRecapShowing: true)
        clock.resume(reason: .touching, now: startDate.addingTimeInterval(5))
        update(clock: clock, isRecapShowing: true)
        #expect(musicPlayer.operations == [.play(volume: RecapTuning.standard.musicVolume), .pause, .play(volume: RecapTuning.standard.musicVolume)])
    }

    /// 止めたまま閉じた時は、続きからではなく頭に戻して止める
    @Test func closingWhilePausedStopsMusic() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        clock.pause(reason: .touching, now: startDate)
        update(clock: clock, isRecapShowing: false)
        #expect(musicPlayer.operations == [.stop])
    }

    /// 設定の「音楽」を切っている時は、開いても時計を動かし直しても鳴らさない
    @Test func musicDisabledNeverPlays() {
        var clock = RecapPlaybackClock(pageCount: 3, startDate: startDate)
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        clock.pause(reason: .touching, now: startDate.addingTimeInterval(1))
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
        clock.resume(reason: .touching, now: startDate.addingTimeInterval(2))
        update(clock: clock, isRecapShowing: true, isMusicEnabled: false)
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

    /// 曲を鳴らす見本を渡した振り返りの画面を window に出し、その window を返す
    private func showRecapPlayerView() throws -> UIWindow {
        let window = UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(
            rootView: RecapPlayerView(
                pages: [PhotoCountPage(year: 2026, photoCount: 3_482)],
                year: 2026,
                tuning: .standard,
                musicPlayer: musicPlayer,
                onClose: {},
                onSelectYearHighlights: { _ in }
            )
        )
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
