import AVFoundation

/// 設定の「音楽」(振り返りで曲を流すか) を保存する、UserDefaults のキー
nonisolated let recapMusicEnabledUserDefaultsKey = "isRecapMusicEnabled"

/// 設定の「音楽」を一度も変えていない時の値
/// true: owner の指定「音楽もアップビートの音楽をのせて」(https://github.com/bannzai/syashin-de-furikaeru/issues/1#issuecomment-7450530560 ) で、曲は振り返りの体験の一部のため、切るのは利用者が選んだ時だけにする
nonisolated let recapMusicEnabledByDefault = true

/// アプリに同梱した振り返りの曲のファイル名 (拡張子なし)。出どころは assets/CREDITS.md
nonisolated let recapMusicResourceName = "recap-music"

/// 振り返りの曲を鳴らすもの。本物は BundledRecapMusicPlayer、テストでは音を出さずに呼ばれた操作を記録する見本を渡す
protocol RecapMusicPlaying: AnyObject {
    /// volume (0〜1) の大きさで鳴らす。止めていた時は止めた所から続け、鳴らしている時は大きさだけを変える
    func play(volume: Double)
    /// 今の所で止める。次の play(volume:) で続きから鳴らす
    func pause()
    /// 止めて頭に戻す。次の play(volume:) で頭から鳴らす
    func stop()
}

/// 振り返りの曲を musicPlayer で、振り返りの今の状態に合わせて鳴らす・止める。何度呼んでも、同じ状態なら同じ結果になる。
/// isMusicEnabled は設定の「音楽」、isRecapShowing は振り返りの画面が出ているか、isSceneInactive はアプリが前に出ていないか (RecapPlaybackClock.isSceneInactive)、volume は調整する値の音楽の音量。
/// 音楽を切っている時と画面が消えた時は頭に戻して止め、アプリが前に出ていない間は今の所で止め、それ以外は volume を 0〜1 に収めて鳴らす。
/// 指を置いている間・長押しの間・共有と入れ替えのシートを開いている間 (ページの進み方の時計だけを止める理由) は曲を止めない (owner の指定「通してBGMを流す」。issue #87)
func updateRecapMusic(musicPlayer: any RecapMusicPlaying, isMusicEnabled: Bool, isRecapShowing: Bool, isSceneInactive: Bool, volume: Double) {
    guard isMusicEnabled && isRecapShowing else {
        musicPlayer.stop()
        return
    }
    guard !isSceneInactive else {
        musicPlayer.pause()
        return
    }
    // 0〜1: AVAudioPlayer の volume が受け付ける範囲 (開発者メニューの入力欄は上限を持たないため、ここで収める)。
    // 出典: 「This property supports values ranging from 0.0 for silence to 1.0 for full volume.」 https://developer.apple.com/documentation/avfaudio/avaudioplayer/volume
    musicPlayer.play(volume: min(max(volume, 0), 1))
}

/// 同梱の曲 (recapMusicResourceName) を AVAudioPlayer で鳴らす、振り返りの曲の本物。曲は終わると頭から繰り返す。
/// 作っただけではファイルを読まず、最初の play(volume:) で読む (振り返りの画面は作り直されるたびにこの値を作るが、使うのは最初の 1 つだけのため)
final class BundledRecapMusicPlayer: RecapMusicPlaying {
    /// 曲を鳴らしているもの。最初の play(volume:) で作る。曲を読めなかった時は nil のまま。テストが再生の位置・繰り返し・大きさを読むため、書き換えはこの型の中だけにする
    private(set) var audioPlayer: AVAudioPlayer?

    /// 曲を読んでいなければ読み、volume の大きさで鳴らす。曲を読めない時と音を出す準備ができない時は鳴らさない (振り返りは曲が無くても見られるため、画面を止めない)
    func play(volume: Double) {
        if audioPlayer == nil {
            guard let url = Bundle.main.url(forResource: recapMusicResourceName, withExtension: "m4a") else { return }
            // .ambient: 消音スイッチが入っている時は鳴らさず、ほかのアプリの音楽を止めない種類 (issue #41 の指定)。
            // 出典: 「When you use this category, audio from other apps mixes with your audio. Screen locking and the Silent switch (on iPhone, the Ring/Silent switch) silence your audio.」 https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/ambient
            // 種類を .ambient にできなかった時は鳴らさない (既定の種類で鳴らすと、ほかのアプリの音楽を止めるため)。次の play(volume:) でやり直す
            do {
                try AVAudioSession.sharedInstance().setCategory(.ambient)
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {
                return
            }
            audioPlayer = try? AVAudioPlayer(contentsOf: url)
            // -1: 止めるまで繰り返す。出典: 「Set a negative integer value to loop the sound continuously until you call the stop() method.」 https://developer.apple.com/documentation/avfaudio/avaudioplayer/numberofloops
            audioPlayer?.numberOfLoops = -1
        }
        audioPlayer?.volume = Float(volume)
        audioPlayer?.play()
    }

    /// 今の所で止める。曲を読んでいない時は何もしない。
    /// 次の play(volume:) で続きから鳴る (出典: 「It leaves the audio ready to resume playback from where it stops.」 https://developer.apple.com/documentation/avfaudio/avaudioplayer/pause() )
    func pause() {
        audioPlayer?.pause()
    }

    /// 止めて頭に戻す。曲を読んでいない時は何もしない。
    /// AVAudioPlayer の stop は頭に戻さないため、再生の位置を 0 にする (出典: 「It doesn’t reset the player’s currentTime value to 0, so playback resumes from where it stops.」 https://developer.apple.com/documentation/avfaudio/avaudioplayer/stop() )
    func stop() {
        audioPlayer?.stop()
        audioPlayer?.currentTime = 0
    }
}
