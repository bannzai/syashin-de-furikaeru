import AVFoundation
import SwiftUI

/// 振り返りの動画を書き出せなかった理由 (AVFoundation が返したエラー以外)
nonisolated enum RecapVideoError: Error, Equatable {
    /// 動画に入れるページが 1 つも無い
    case noPages
    /// コマを描けなかった
    case renderFailed
    /// 曲のファイルに音が入っていない
    case musicTrackMissing
    /// 動画のファイルを書き終えられず、AVFoundation も理由を返さなかった
    case writeFailed
    /// 映像と音のどちらの入力も、RecapTuning.videoStallLimitSeconds の間 1 つも受け取らなかった。input は、止まった時に足そうとしていた入力
    case inputStalled(input: RecapVideoInput)
}

/// 動画の writer の入力の種類
nonisolated enum RecapVideoInput: Equatable {
    /// 映像のコマの入力
    case video
    /// 音の入力
    case audio
}

/// 振り返りの動画の書き出しの終わり方
nonisolated enum RecapVideoExportOutcome: Equatable {
    /// 書き出した動画のファイル
    case exported(URL)
    /// 書き出せなかった
    case failed
    /// 利用者が取り消した。動画のファイルは残っていない
    case cancelled
}

/// 動画のファイルを返す書き出し exportTask が、後片付けまで終わるのを待って、終わり方を返す。
/// 書き終えるのと同時に取り消されていた時は、取り消しとして扱い、書き終えたファイルを消す
func recapVideoExportOutcome(exportTask: Task<URL, any Error>) async -> RecapVideoExportOutcome {
    switch await exportTask.result {
    case .success(let fileURL) where exportTask.isCancelled:
        try? FileManager.default.removeItem(at: fileURL)
        return .cancelled
    case .success(let fileURL):
        return .exported(fileURL)
    case .failure:
        return exportTask.isCancelled ? .cancelled : .failed
    }
}

/// 振り返りの動画に入れる曲のファイル。設定の「音楽」(isMusicEnabled) を切っている時は nil で、動画にも音を入れない (音の無い動画を共有したい人が選べる手段になる)
func recapVideoMusicURL(isMusicEnabled: Bool) -> URL? {
    isMusicEnabled ? Bundle.main.url(forResource: recapMusicResourceName, withExtension: "m4a") : nil
}

/// 動画の音を読み書きする時の 1 秒あたりのサンプルの数。44,100: 同梱の曲 (recap-music.m4a) の値 (afinfo で確かめた)。変えると音の高さを変えない変換が余分に入る
private nonisolated let recapVideoAudioSampleRate = 44_100

/// 動画の音の左右のチャンネルの数。2: 同梱の曲がステレオのため (afinfo で確かめた)
private nonisolated let recapVideoAudioChannelCount = 2

/// 1 つの書き出しで、映像と音のどちらかの入力が最後に受け取った時刻。映像と音の流れが同じ記録を見て、両方とも止まったかを判定する
@MainActor final class RecapVideoAppendProgress {
    /// 最後にどちらかの入力が受け取った時刻。作った時は作った時刻
    private(set) var lastAppendedAt = ContinuousClock.now

    /// 入力が受け取ったことを記録する
    func recordAppend() {
        lastAppendedAt = .now
    }
}

/// input に足す append を、受け取られる (true を返す) まで retryInterval ごと (止まったとみなすまでの残りが短い時は残りだけ待って) に試す。
/// progress の時刻から stallLimit の間、映像と音のどちらの入力も受け取らなければ RecapVideoError.inputStalled を投げる。append が投げたエラー (writer の失敗) と取り消しはそのまま投げる。
/// AVFoundation の待つ append (PixelBufferReceiver.append(_:with:)・SampleBufferReceiver.append(_:)) は「受け取れる状態になるまで待つ」と説明されているが、
/// 映像の入力が受け取れる状態 (isReadyForMoreMediaData が true) のまま 60 秒以上待ちから戻らないことがあった (issue #123。Devin の simulator で 20 回中 5〜7 回) ため使わない
@MainActor func appendRecapVideoSample(input: RecapVideoInput, progress: RecapVideoAppendProgress, retryInterval: Duration, stallLimit: Duration, append: () throws -> Bool) async throws {
    while try !append() {
        let stalledDuration = ContinuousClock.now - progress.lastAppendedAt
        if stalledDuration >= stallLimit {
            throw RecapVideoError.inputStalled(input: input)
        }
        // retryInterval が止まったとみなすまでの残りより長い時 (開発者メニューで変えた時) も、stallLimit を過ぎてから眠り続けないようにする
        try await Task.sleep(for: min(retryInterval, stallLimit - stalledDuration))
    }
    progress.recordAppend()
}

/// 振り返りのページの並び recapPages のうち、動画に入れるページ。最後のページ (共有のボタンのページ) を除く。
/// includesPlacesAndPeople が false の時は、行った場所のページ (地図と地名) と一緒に写った人のページ (顔の切り抜き) も除く (利用者が最後のページで入れると選んだ時だけ入れる。owner の決定。issue #133)。
/// 顔を調べている途中の人のページも、入れる時は振り返りに出ているとおりに入れる
nonisolated func recapVideoPages(recapPages: [any RecapPage], includesPlacesAndPeople: Bool) -> [any RecapPage] {
    recapPages.dropLast().filter { includesPlacesAndPeople || !($0 is PlacesPage || $0 is PeoplePage) }
}

/// pages が順に移り変わる動画の長さ (秒)。1 ページの長さは、アプリの中で次のページへ進むまでの秒数と同じ
nonisolated func recapVideoDurationSeconds(pageCount: Int, tuning: RecapTuning) -> Double {
    Double(pageCount) * max(tuning.pageDurationSeconds, minimumRecapPageDurationSeconds)
}

/// 書き出す大きさの length (ピクセル) を、動画に使える偶数に切り下げた値 (2 以上)。H.264 の 4:2:0 は縦と横の 2 ピクセルごとに 1 つの色を持つため、奇数の大きさを表せない
nonisolated func recapVideoPixelLength(length: Int) -> Int {
    max(length, 2) / 2 * 2
}

/// pages を渡した順に、アプリの中と同じ進み方で移り変わらせた動画 (MP4) を directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする。
/// musicURL の曲を音に入れる。nil の時は音を入れない。1 コマ書くごとに、書き終えた割合 (0〜1) を渡して onProgress を呼ぶ。
/// 書き終えられない時と、呼び出し元の Task が取り消された時は、書きかけのファイルを消してエラーを投げる
@MainActor func writeRecapVideo(pages: [any RecapPage], tuning: RecapTuning, musicURL: URL?, directory: URL, fileName: String, onProgress: (Double) -> Void) async throws -> URL {
    guard !pages.isEmpty else {
        throw RecapVideoError.noPages
    }
    let fileURL = directory.appending(path: fileName)
    // AVAssetWriter は既にあるファイルに書けない
    try? FileManager.default.removeItem(at: fileURL)
    let writer = try AVAssetWriter(outputURL: fileURL, fileType: .mp4)
    do {
        try await writeRecapVideoSamples(writer: writer, pages: pages, tuning: tuning, musicURL: musicURL, onProgress: onProgress)
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else {
            throw writer.error ?? RecapVideoError.writeFailed
        }
        return fileURL
    } catch {
        if writer.status == .writing {
            writer.cancelWriting()
        }
        try? FileManager.default.removeItem(at: fileURL)
        throw error
    }
}

/// writer に pages の全部のコマと musicURL の音を足し終え、動画の終わりの時刻を決める。writer を始めるが、書き終える (finishWriting) のは呼び出し元。
/// コマと音は並行して足す。writer は入力ごとに受け取れるかを決め、片方の続きが来るまでもう片方を待たせる (AVAssetWriterInput.h の readyForMoreMediaData と markAsFinished の説明) ため、
/// 1 つの流れで順に足すと、片方の受け取りを待ったままもう片方を足せずに止まる (18 ページの動画で止まった。issue #113)
@MainActor private func writeRecapVideoSamples(writer: AVAssetWriter, pages: [any RecapPage], tuning: RecapTuning, musicURL: URL?, onProgress: (Double) -> Void) async throws {
    let pixelSize = CVImageSize(width: recapVideoPixelLength(length: tuning.exportPixelWidth), height: recapVideoPixelLength(length: tuning.exportPixelHeight))
    let duration = CMTime(seconds: recapVideoDurationSeconds(pageCount: pages.count, tuning: tuning), preferredTimescale: CMTimeScale(recapVideoAudioSampleRate))

    let pixelBufferAttributes = CVPixelBufferCreationAttributes(pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA), size: pixelSize)
    let videoReceiver = writer.inputPixelBufferReceiver(for: recapVideoInput(pixelSize: pixelSize), pixelBufferAttributes: pixelBufferAttributes)
    var music: (reader: AVAssetReader, provider: AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>>, receiver: AVAssetWriterInput.SampleBufferReceiver)?
    if let musicURL {
        let (reader, output) = try await recapVideoMusicReader(musicURL: musicURL, duration: duration, tuning: tuning)
        music = (reader, reader.outputProvider(for: output), writer.inputReceiver(for: recapVideoAudioInput()))
        try reader.start()
    }
    try writer.start()
    writer.startSession(atSourceTime: .zero)
    let progress = RecapVideoAppendProgress()

    let musicTask = music.map { music in
        Task {
            try await appendRecapVideoMusic(writer: writer, reader: music.reader, provider: music.provider, receiver: music.receiver, tuning: tuning, progress: progress)
        }
    }
    do {
        try await appendRecapVideoFrames(writer: writer, receiver: videoReceiver, attributes: pixelBufferAttributes, pages: pages, tuning: tuning, progress: progress, onProgress: onProgress)
    } catch {
        // 呼び出し元は書きかけの動画を取り消す (cancelWriting)。足している途中に取り消せない (AVAssetWriter.h) ため、音を足し終えるのを待ってから投げる
        musicTask?.cancel()
        _ = await musicTask?.result
        throw error
    }
    try await musicTask?.value
    writer.endSession(atSourceTime: duration)
}

/// writer の映像の入力 receiver に、pages を移り変わらせた全部のコマを時刻の順に足す。
/// 終わる時は途中で失敗・取り消しになった時も receiver を閉じる。閉じないと、writer が続きのコマを待って音を受け取らなくなる
@MainActor private func appendRecapVideoFrames(writer: AVAssetWriter, receiver: AVAssetWriterInput.PixelBufferReceiver, attributes: CVPixelBufferCreationAttributes, pages: [any RecapPage], tuning: RecapTuning, progress: RecapVideoAppendProgress, onProgress: (Double) -> Void) async throws {
    defer {
        if writer.status == .writing {
            receiver.finish()
        }
    }
    let framesPerSecond = max(tuning.videoFramesPerSecond, 1)
    // 0 秒から始めた時計に、コマの時刻を渡す。画面と同じ時計を使い、ページの進み方を画面と同じにする
    let startDate = Date(timeIntervalSinceReferenceDate: 0)
    let clock = RecapPlaybackClock(pageCount: pages.count, startDate: startDate)
    let frameCount = max(Int((recapVideoDurationSeconds(pageCount: pages.count, tuning: tuning) * Double(framesPerSecond)).rounded()), 1)
    // 動きが終わった後は同じ絵のままのページの、動きが終わった絵。ページが替わるまで描き直さずに使う
    var stillFrame: (pageIndex: Int, pixelBuffer: CVReadOnlyPixelBuffer)?
    for frameIndex in 0..<frameCount {
        try Task.checkCancellation()
        let frameTime = CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(framesPerSecond))
        let position = clock.position(now: startDate.addingTimeInterval(Double(frameIndex) / Double(framesPerSecond)), pageDurationSeconds: tuning.pageDurationSeconds)
        if let stillFrame, stillFrame.pageIndex == position.pageIndex {
            try await appendRecapVideoSample(input: .video, progress: progress, retryInterval: .milliseconds(tuning.videoAppendRetryMilliseconds), stallLimit: .seconds(tuning.videoStallLimitSeconds)) { try receiver.appendImmediately(stillFrame.pixelBuffer, with: frameTime) }
        } else {
            let pixelBuffer = try renderRecapVideoFrame(pages: pages, position: position, tuning: tuning, attributes: attributes)
            try await appendRecapVideoSample(input: .video, progress: progress, retryInterval: .milliseconds(tuning.videoAppendRetryMilliseconds), stallLimit: .seconds(tuning.videoStallLimitSeconds)) { try receiver.appendImmediately(pixelBuffer, with: frameTime) }
            if pages[position.pageIndex].isStillAfterMotion, position.elapsedSeconds >= recapMotionFinishedSeconds(tuning: tuning) {
                stillFrame = (position.pageIndex, pixelBuffer)
            }
        }
        onProgress(Double(frameIndex + 1) / Double(frameCount))
        // コマを描く処理は画面と同じ MainActor で動くため、コマごとに譲り、進み具合の表示と取り消しのボタンが動くようにする
        await Task.yield()
    }
}

/// writer の音の入力 receiver に、reader の出力 provider が読み出す音を最後まで足す。reader は、読み終えるまで残すために受け取る。
/// 終わる時は途中で失敗・取り消しになった時も receiver を閉じる。閉じないと、writer が続きの音を待ってコマを受け取らなくなる
@MainActor private func appendRecapVideoMusic(
    writer: AVAssetWriter,
    reader: AVAssetReader,
    provider: AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>>,
    receiver: AVAssetWriterInput.SampleBufferReceiver,
    tuning: RecapTuning,
    progress: RecapVideoAppendProgress
) async throws {
    defer {
        if writer.status == .writing {
            receiver.finish()
        }
        withExtendedLifetime(reader) {}
    }
    while let sampleBuffer = try await provider.next() {
        try Task.checkCancellation()
        // 書き手が失敗した (例: コマを書けない大きさで、映像の入力が先に失敗した) 後に音を足すと、MediaToolbox の中で落ちる
        // (assetWriter_finishBuildingAudioTrackWithSourceFormatDescription で EXC_BAD_ACCESS。issue #125 で Devin が取ったスタック)。
        // 受け取れるまで試し直す間にも書き手が失敗しうるため、試すたびに確かめる
        try await appendRecapVideoSample(input: .audio, progress: progress, retryInterval: .milliseconds(tuning.videoAppendRetryMilliseconds), stallLimit: .seconds(tuning.videoStallLimitSeconds)) {
            guard writer.status == .writing else {
                throw writer.error ?? RecapVideoError.writeFailed
            }
            return try receiver.appendImmediately(sampleBuffer)
        }
    }
}

/// pixelSize (ピクセル。縦横とも偶数) の絵を H.264 にして書く入力。H.264 にするのは、共有した先のアプリと端末が HEVC を読めるとは限らないため
private nonisolated func recapVideoInput(pixelSize: CVImageSize) -> AVAssetWriterInput {
    AVAssetWriterInput(
        mediaType: .video,
        outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: pixelSize.width,
            AVVideoHeightKey: pixelSize.height,
            // BT.709: HD の動画の標準の色。付けないと、再生する側が大きさから色を推測する
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
    )
}

/// 音を AAC にして書く入力
private nonisolated func recapVideoAudioInput() -> AVAssetWriterInput {
    AVAssetWriterInput(
        mediaType: .audio,
        outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: recapVideoAudioSampleRate,
            AVNumberOfChannelsKey: recapVideoAudioChannelCount,
            // 128,000: 同梱の曲 (約 98 kbps の AAC。afinfo で確かめた) を圧縮し直すため、元より少し高くする
            AVEncoderBitRateKey: 128_000,
        ]
    )
}

/// musicURL の曲を頭から duration の長さだけ読む読み手と、その出力。曲が duration より短い時は頭から繰り返し (アプリの中の振り返りと同じ)、長い時は duration で切る。
/// 大きさはアプリの中と同じ tuning.musicVolume (0〜1 に収める) にし、終わりの tuning.videoMusicFadeOutSeconds 秒で 0 まで下げる
@MainActor private func recapVideoMusicReader(musicURL: URL, duration: CMTime, tuning: RecapTuning) async throws -> (reader: AVAssetReader, output: AVAssetReaderAudioMixOutput) {
    let composition = AVMutableComposition()
    let asset = AVURLAsset(url: musicURL)
    guard
        let musicTrack = try await asset.loadTracks(withMediaType: .audio).first,
        let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
    else {
        throw RecapVideoError.musicTrackMissing
    }
    let musicTimeRange = try await musicTrack.load(.timeRange)
    guard musicTimeRange.duration > .zero else {
        throw RecapVideoError.musicTrackMissing
    }
    var insertedDuration = CMTime.zero
    while insertedDuration < duration {
        let insertingDuration = min(musicTimeRange.duration, duration - insertedDuration)
        // トラックは元の asset を弱く参照する (AVAssetTrack.h の asset が weak) ため、トラックを使い終えるまで asset を残す
        try withExtendedLifetime(asset) {
            try compositionTrack.insertTimeRange(CMTimeRange(start: musicTimeRange.start, duration: insertingDuration), of: musicTrack, at: insertedDuration)
        }
        insertedDuration = insertedDuration + insertingDuration
    }

    let volume = Float(min(max(tuning.musicVolume, 0), 1))
    let volumeParameters = AVMutableAudioMixInputParameters(track: compositionTrack)
    volumeParameters.setVolume(volume, at: .zero)
    let fadeOutDuration = min(CMTime(seconds: max(tuning.videoMusicFadeOutSeconds, 0), preferredTimescale: duration.timescale), duration)
    if fadeOutDuration > .zero {
        volumeParameters.setVolumeRamp(fromStartVolume: volume, toEndVolume: 0, timeRange: CMTimeRange(start: duration - fadeOutDuration, duration: fadeOutDuration))
    }
    let audioMix = AVMutableAudioMix()
    audioMix.inputParameters = [volumeParameters]

    let output = AVAssetReaderAudioMixOutput(
        audioTracks: [compositionTrack],
        audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: recapVideoAudioSampleRate,
            AVNumberOfChannelsKey: recapVideoAudioChannelCount,
        ]
    )
    output.audioMix = audioMix
    return (try AVAssetReader(asset: composition), output)
}

/// pages の position の時点の絵を、attributes の大きさの動画の 1 コマに描いて返す
@MainActor private func renderRecapVideoFrame(pages: [any RecapPage], position: RecapPlaybackPosition, tuning: RecapTuning, attributes: CVPixelBufferCreationAttributes) throws -> CVReadOnlyPixelBuffer {
    let pixelBuffer = try CVMutablePixelBuffer(attributes)
    try pixelBuffer.withUnsafeBuffer { buffer in
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer),
                width: attributes.size.width,
                height: attributes.size.height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                // kCVPixelFormatType_32BGRA の並び
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            )
        else {
            throw RecapVideoError.renderFailed
        }
        drawRecapContent(
            content: RecapFrameView(pages: pages, position: position, tuning: tuning, size: CGSize(width: attributes.size.width, height: attributes.size.height)),
            context: context
        )
    }
    return CVReadOnlyPixelBuffer(pixelBuffer)
}
