import AVFoundation
import SwiftUI
import Testing

@testable import SyashinDeFurikaeru

/// 上の 4 分の 1 が白で、残りが 1 色のページ。動画のどの時刻にどのページが出ているかと、上下が逆になっていないかを色で見分けるためのもの
private nonisolated struct ColorStubPage: RecapPage {
    /// ページの色
    let backgroundColor: RecapColor
    /// 黒
    var foregroundColor: RecapColor { .ink }
    /// 名前は使わない
    var pageName: LocalizedStringResource { "Stub" }

    /// 画面の上の 4 分の 1 を覆う白い四角
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] {
        [RecapHeroElement(id: "stub", kind: .roundedRectangle(cornerRadius: 0), frame: CGRect(x: 0, y: 0, width: 1, height: 0.25), color: RecapColor(red: 1, green: 1, blue: 1))]
    }

    /// ページだけの要素は描かない
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView { AnyView(EmptyView()) }
}

/// 出てから 4 秒までは黒、その後は白い四角を画面いっぱいに描くページ。動きが終わる秒数の後も絵が変わる
private nonisolated struct MovingStubPage: RecapPage {
    /// 黒
    var backgroundColor: RecapColor { .ink }
    /// 黒
    var foregroundColor: RecapColor { .ink }
    /// 名前は使わない
    var pageName: LocalizedStringResource { "Stub" }
    /// 4 秒の時に絵が変わる
    var isStillAfterMotion: Bool { false }

    /// 動く要素は無い
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement] { [] }

    /// 画面いっぱいの四角
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView {
        AnyView((elapsedSeconds < 4 ? Color.black : Color.white).frame(width: size.width, height: size.height))
    }
}

/// 赤・緑・青のページ。動画の圧縮で色が少し変わっても、いちばん強い色で見分けられる
private let colorPages: [any RecapPage] = [
    ColorStubPage(backgroundColor: RecapColor(red: 1, green: 0, blue: 0)),
    ColorStubPage(backgroundColor: RecapColor(red: 0, green: 1, blue: 0)),
    ColorStubPage(backgroundColor: RecapColor(red: 0, green: 0, blue: 1)),
]

/// 同梱の曲 (133 秒)
private var musicURL: URL? {
    recapVideoMusicURL(isMusicEnabled: true)
}

/// 小さい絵 (90 × 160) で 1 ページを pageDurationSeconds 秒見せる、テストの時間を短くした調整する値
private func smallVideoTuning(pageDurationSeconds: Double, framesPerSecond: Int) -> RecapTuning {
    var tuning = RecapTuning.standard
    tuning.exportPixelWidth = 90
    tuning.exportPixelHeight = 160
    tuning.pageDurationSeconds = pageDurationSeconds
    tuning.videoFramesPerSecond = framesPerSecond
    return tuning
}

/// テストごとの空のフォルダを作って返す
private func makeVideoDirectory() throws -> URL {
    let directory = URL.temporaryDirectory.appending(path: "RecapVideoTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// asset の音の、startSeconds 秒から durationSeconds 秒の間でいちばん大きい音の大きさ (0〜1)。音が無い時は 0
private func audioPeak(asset: AVURLAsset, startSeconds: Double, durationSeconds: Double) async throws -> Float {
    let reader = try AVAssetReader(asset: asset)
    reader.timeRange = CMTimeRange(start: CMTime(seconds: startSeconds, preferredTimescale: 44_100), duration: CMTime(seconds: durationSeconds, preferredTimescale: 44_100))
    let provider = reader.outputProvider(
        for: AVAssetReaderTrackOutput(
            track: try #require(try await asset.loadTracks(withMediaType: .audio).first),
            outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false]
        )
    )
    try reader.start()
    var peak: Float = 0
    while let sampleBuffer = try await provider.next() {
        peak = max(peak, try sampleBuffer.withUnsafeSampleBuffer { try $0.dataBuffer?.dataBytes().withUnsafeBytes { $0.bindMemory(to: Float.self).map(abs).max() } ?? 0 })
    }
    return peak
}

/// 振り返りの動画を書き出す処理 (writeRecapVideo) のテスト
/// 5 分: 余った Mac で 1 件が数秒で終わった。書き出しがコマか音の受け取りを待ったまま止まった時に、テスト全体を止めずに失敗にする (issue #113 で 40 分止まった)
@MainActor @Suite(.timeLimit(.minutes(5)))
struct RecapVideoTests {
    /// 渡した順にページが入り、上下が逆にならず、長さは「ページの数 × 1 ページを見せる秒数」、大きさとコマ数は調整する値になる。進み具合は増え続けて 1 で終わる
    @Test func videoShowsPagesInOrder() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var progressValues: [Double] = []
        let asset = AVURLAsset(
            url: try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 2, framesPerSecond: 10), musicURL: musicURL, directory: directory, fileName: "video.mp4") {
                progressValues.append($0)
            }
        )
        #expect(abs(try await asset.load(.duration).seconds - 6) < 0.05)
        let videoTrack = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await videoTrack.load(.naturalSize) == CGSize(width: 90, height: 160))
        #expect(abs(try await videoTrack.load(.nominalFrameRate) - 10) < 0.1)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        // 各ページの、切り替わりが終わった後の時刻 (1.5 秒) と、次のページへ替わる直前の時刻 (1.9 秒)
        for (pageIndex, strongest) in [\(red: UInt8, green: UInt8, blue: UInt8).red, \.green, \.blue].enumerated() {
            for seconds in [1.5, 1.9] {
                let image = try await generator.image(at: CMTime(seconds: Double(pageIndex) * 2 + seconds, preferredTimescale: 600)).image
                let bottom = try #require(rgbPixel(image: image, x: 45, y: 120))
                // 200・80: 圧縮で変わった色でも、そのページの色 (255) とほかの色 (0) を見分けられる境
                #expect(bottom[keyPath: strongest] > 200)
                #expect([bottom.red, bottom.green, bottom.blue].count { $0 < 80 } == 2)
                let top = try #require(rgbPixel(image: image, x: 45, y: 15))
                #expect(min(top.red, top.green, top.blue) > 200)
            }
        }
        #expect(progressValues.count == 60)
        #expect(progressValues == progressValues.sorted())
        #expect(progressValues.last == 1)
    }

    /// 見本の振り返りでは、既定 (入れない側) の動画に、最後の共有のページと、行った場所のページと一緒に写った人のページが入らず、残りのページがアプリの中と同じ順で入り、音も入る。
    /// 動画の長さは、入るページの数 × 1 ページの秒数になる
    @Test func sampleRecapVideoLeavesOutPlacesAndPeopleByDefault() async throws {
        registerRecapFonts()
        let pages = try await sampleRecapPages(photoCount: 3_482, rewriteEvaluation: { $0 }, yearCommentText: sampleRecapYearComment, placeName: { $0 })
        let videoPages = recapVideoPages(recapPages: pages, includesPlacesAndPeople: false)
        #expect(pages.last is ShareSummaryPage)
        #expect(pages.contains { $0 is PlacesPage } && pages.contains { $0 is PeoplePage })
        #expect(!videoPages.contains { $0 is PlacesPage || $0 is PeoplePage })
        #expect(videoPages.map { String(localized: $0.pageName) } == pages.dropLast().filter { !($0 is PlacesPage || $0 is PeoplePage) }.map { String(localized: $0.pageName) })
        // 16: 見本の振り返りの 19 ページから、最後の共有のページ・行った場所・一緒に写った人の 3 ページを除いた数
        #expect(videoPages.count == 16)
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let asset = AVURLAsset(url: try await writeRecapVideo(pages: videoPages, tuning: smallVideoTuning(pageDurationSeconds: 2, framesPerSecond: 2), musicURL: musicURL, directory: directory, fileName: "video.mp4") { _ in })
        // 32: 16 ページ × 2 秒
        #expect(abs(try await asset.load(.duration).seconds - 32) < 0.05)
        #expect(try await audioPeak(asset: asset, startSeconds: 10, durationSeconds: 5) > 0.01)
    }

    /// 最後のページで入れると選んだ時は、最後の共有のページだけを除いた全部のページ (行った場所と一緒に写った人のページを含む) が、アプリの中と同じ順で動画に入る
    @Test func sampleRecapVideoContainsPlacesAndPeopleWhenIncluded() async throws {
        registerRecapFonts()
        let pages = try await sampleRecapPages(photoCount: 3_482, rewriteEvaluation: { $0 }, yearCommentText: sampleRecapYearComment, placeName: { $0 })
        let videoPages = recapVideoPages(recapPages: pages, includesPlacesAndPeople: true)
        #expect(videoPages.map { String(localized: $0.pageName) } == pages.dropLast().map { String(localized: $0.pageName) })
        #expect(videoPages.contains { $0 is PlacesPage } && videoPages.contains { $0 is PeoplePage })
        #expect(videoPages.count == 18)
    }

    /// 顔を調べている途中の人のページも動画に入れる。調べている間だけ点が動き続けるため、同じ絵のままのページにしない
    @Test func peoplePageIsIncludedWhileFinding() {
        #expect(recapVideoPages(recapPages: [PeoplePage(people: nil), colorPages[0]], includesPlacesAndPeople: true).map { $0 is PeoplePage } == [true])
        #expect(!PeoplePage(people: nil).isStillAfterMotion)
        #expect(PeoplePage(people: []).isStillAfterMotion)
    }

    /// 動き続けるページは、動きが終わる秒数の後のコマも描き直す
    @Test func movingPageKeepsMovingInVideo() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let generator = AVAssetImageGenerator(
            asset: AVURLAsset(url: try await writeRecapVideo(pages: [MovingStubPage()], tuning: smallVideoTuning(pageDurationSeconds: 5, framesPerSecond: 5), musicURL: nil, directory: directory, fileName: "video.mp4") { _ in })
        )
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        #expect(recapMotionFinishedSeconds(tuning: .standard) < 3)
        #expect(try #require(rgbPixel(image: try await generator.image(at: CMTime(seconds: 3, preferredTimescale: 600)).image, x: 45, y: 80)).red < 60)
        #expect(try #require(rgbPixel(image: try await generator.image(at: CMTime(seconds: 4.6, preferredTimescale: 600)).image, x: 45, y: 80)).red > 200)
    }

    /// 動画が曲 (133 秒) より長い時は、曲を頭から繰り返して動画の終わりまで鳴らし、終わりで音を小さくする
    @Test func musicRepeatsAndFadesOutInLongVideo() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // 50 秒 × 3 ページ = 150 秒。30: アプリの既定のコマ数で、長い動画でもコマと音の両方を足し終えることを確かめる
        var tuning = smallVideoTuning(pageDurationSeconds: 50, framesPerSecond: 30)
        tuning.videoMusicFadeOutSeconds = 4
        let asset = AVURLAsset(url: try await writeRecapVideo(pages: colorPages, tuning: tuning, musicURL: musicURL, directory: directory, fileName: "video.mp4") { _ in })
        #expect(abs(try await asset.load(.duration).seconds - 150) < 0.05)
        let repeatedPeak = try await audioPeak(asset: asset, startSeconds: 136, durationSeconds: 9)
        #expect(repeatedPeak > 0.01)
        #expect(try await audioPeak(asset: asset, startSeconds: 149.8, durationSeconds: 0.2) < repeatedPeak * 0.2)
    }

    /// 曲を渡さない時は、音のトラックが無い動画になる
    @Test func videoWithoutMusicHasNoAudioTrack() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let asset = AVURLAsset(url: try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: nil, directory: directory, fileName: "video.mp4") { _ in })
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
    }

    /// 同じ名前のファイルがある時は、上書きする
    @Test func overwritesSameName() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("old".utf8).write(to: directory.appending(path: "video.mp4"))
        _ = try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: nil, directory: directory, fileName: "video.mp4") { _ in }
        #expect(abs(try await AVURLAsset(url: directory.appending(path: "video.mp4")).load(.duration).seconds - 3) < 0.05)
    }

    /// 書いている途中で取り消すと、取り消しのエラーを投げ、書きかけのファイルを残さない
    @Test func cancellationRemovesFile() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var task: Task<URL, any Error>?
        var lastProgress = 0.0
        task = Task {
            try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 5, framesPerSecond: 10), musicURL: musicURL, directory: directory, fileName: "video.mp4") {
                lastProgress = $0
                if $0 > 0.2 {
                    task?.cancel()
                }
            }
        }
        await #expect(throws: CancellationError.self) { try await task?.value }
        #expect(lastProgress > 0.2)
        #expect(lastProgress < 0.5)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    /// 曲のファイルを読めない時はエラーを投げ、書きかけのファイルを残さない
    @Test func unreadableMusicThrowsAndRemovesFile() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        await #expect(throws: (any Error).self) {
            try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: directory.appending(path: "missing.m4a"), directory: directory, fileName: "video.mp4") { _ in }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    /// 動画のコマを書けない大きさの時はエラーを投げ、書きかけのファイルを残さない
    @Test func unwritableFrameSizeThrowsAndRemovesFile() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var tuning = smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5)
        // 100000: H.264 で書ける大きさを大きく超え、開発者メニューで失敗のアラートを出した時と同じ値
        tuning.exportPixelHeight = 100_000
        await #expect(throws: (any Error).self) {
            try await writeRecapVideo(pages: colorPages, tuning: tuning, musicURL: musicURL, directory: directory, fileName: "video.mp4") { _ in }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    /// 音の入っていないファイルを曲に渡した時は、音が無いというエラーを投げ、書きかけのファイルを残さない
    @Test func musicWithoutAudioTrackThrows() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let silentVideoURL = try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: nil, directory: directory, fileName: "silent.mp4") { _ in }
        await #expect(throws: RecapVideoError.musicTrackMissing) {
            try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: silentVideoURL, directory: directory, fileName: "video.mp4") { _ in }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()) == ["silent.mp4"])
    }

    /// 動画の音の大きさは調整する値の音楽の音量になる。0 は無音、1 より大きい値は 1 と同じ
    @Test func musicVolumeFollowsTuning() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var peaks: [Float] = []
        for musicVolume in [0, 0.25, 1, 5] {
            var tuning = smallVideoTuning(pageDurationSeconds: 2, framesPerSecond: 5)
            tuning.musicVolume = musicVolume
            peaks.append(
                try await audioPeak(
                    asset: AVURLAsset(url: try await writeRecapVideo(pages: colorPages, tuning: tuning, musicURL: musicURL, directory: directory, fileName: "video.mp4") { _ in }),
                    startSeconds: 1,
                    durationSeconds: 2
                )
            )
        }
        // 0.001・0.05: AAC の圧縮で元の音と少し変わる分の見当
        #expect(peaks[0] < 0.001)
        #expect(peaks[2] > 0.01)
        #expect(abs(peaks[1] / peaks[2] - 0.25) < 0.05)
        #expect(abs(peaks[3] / peaks[2] - 1) < 0.05)
    }

    /// 終わりで音を小さくする秒数が 0 の時は終わりまで同じ大きさで鳴らし、動画より長い時は始めから小さくしていく
    @Test func fadeOutSecondsAtBoundaries() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var endPeaks: [Float] = []
        for videoMusicFadeOutSeconds in [0.0, 100] {
            var tuning = smallVideoTuning(pageDurationSeconds: 2, framesPerSecond: 5)
            tuning.videoMusicFadeOutSeconds = videoMusicFadeOutSeconds
            let asset = AVURLAsset(url: try await writeRecapVideo(pages: colorPages, tuning: tuning, musicURL: musicURL, directory: directory, fileName: "video.mp4") { _ in })
            #expect(abs(try await asset.load(.duration).seconds - 6) < 0.05)
            // 6 秒の動画の終わりの 1 秒。6 秒かけて小さくすると、大きさは 1/6 以下になる
            endPeaks.append(try await audioPeak(asset: asset, startSeconds: 5, durationSeconds: 1))
        }
        #expect(endPeaks[0] > 0.01)
        #expect(endPeaks[1] < endPeaks[0] * 0.25)
    }

    /// コマ数が 0 の時は 1 秒に 1 コマ、1 ページの秒数が下限より短い時は下限の秒数で書き出す
    @Test func raisesTooSmallTuningToMinimum() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var progressCount = 0
        _ = try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 2, framesPerSecond: 0), musicURL: nil, directory: directory, fileName: "video.mp4") { _ in progressCount += 1 }
        #expect(progressCount == 6)
        #expect(recapVideoDurationSeconds(pageCount: 3, tuning: smallVideoTuning(pageDurationSeconds: 0, framesPerSecond: 5)) == 3 * minimumRecapPageDurationSeconds)
    }

    /// 設定の「音楽」が入の時は同梱の曲を動画に入れ、切の時は入れない
    @Test func musicFollowsSetting() {
        #expect(recapVideoMusicURL(isMusicEnabled: true)?.lastPathComponent == "recap-music.m4a")
        #expect(recapVideoMusicURL(isMusicEnabled: false) == nil)
    }

    /// 書き出せた時は動画のファイルを、書き出せなかった時は失敗を返す
    @Test func outcomeOfFinishedExport() async {
        let fileURL = URL(filePath: "/video.mp4")
        #expect(await recapVideoExportOutcome(exportTask: Task { fileURL }) == .exported(fileURL))
        #expect(await recapVideoExportOutcome(exportTask: Task { throw RecapVideoError.writeFailed }) == .failed)
    }

    /// 取り消した書き出しは、失敗ではなく取り消しになる。終わりを待った後はファイルが残っていないため、すぐ後の同じ名前の書き出しが残る
    @Test func cancelledExportLeavesNextExport() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var exportTask: Task<URL, any Error>?
        let cancelledTask = Task {
            try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 5, framesPerSecond: 10), musicURL: musicURL, directory: directory, fileName: "video.mp4") {
                if $0 > 0.2 {
                    exportTask?.cancel()
                }
            }
        }
        exportTask = cancelledTask
        #expect(await recapVideoExportOutcome(exportTask: cancelledTask) == .cancelled)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
        let nextAsset = AVURLAsset(
            url: try await writeRecapVideo(pages: colorPages, tuning: smallVideoTuning(pageDurationSeconds: 1, framesPerSecond: 5), musicURL: nil, directory: directory, fileName: "video.mp4") { _ in }
        )
        #expect(FileManager.default.fileExists(atPath: nextAsset.url.path()))
        #expect(abs(try await nextAsset.load(.duration).seconds - 3) < 0.05)
    }

    /// 書き終えるのと同時に取り消された時は、取り消しになり、書き終えたファイルを消す
    @Test func cancellationAfterWritingRemovesFile() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appending(path: "video.mp4")
        try Data("video".utf8).write(to: fileURL)
        let exportTask: Task<URL, any Error> = Task { fileURL }
        _ = await exportTask.result
        exportTask.cancel()
        #expect(await recapVideoExportOutcome(exportTask: exportTask) == .cancelled)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path()))
    }

    /// 共有シートを閉じると、共有に渡したファイルが消え、共有シートが閉じたままになる
    @Test func closingShareSheetRemovesSharedFile() throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appending(path: "video.mp4")
        try Data("video".utf8).write(to: fileURL)
        var sharedFileURL: URL? = fileURL
        let isPresented = recapShareSheetIsPresented(sharedFileURL: Binding(get: { sharedFileURL }, set: { sharedFileURL = $0 }))
        #expect(isPresented.wrappedValue)
        isPresented.wrappedValue = false
        #expect(!isPresented.wrappedValue)
        #expect(sharedFileURL == nil)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path()))
    }

    /// 入れるページが無い時はエラーを投げ、ファイルを作らない
    @Test func noPagesThrows() async throws {
        let directory = try makeVideoDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        await #expect(throws: RecapVideoError.noPages) {
            try await writeRecapVideo(pages: [], tuning: .standard, musicURL: nil, directory: directory, fileName: "video.mp4") { _ in }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    /// 動画の大きさは偶数に切り下げ、2 より小さくしない
    @Test(arguments: [(1080, 1080), (1081, 1080), (3, 2), (1, 2), (0, 2), (-5, 2)])
    func pixelLengthIsEven(length: Int, expected: Int) {
        #expect(recapVideoPixelLength(length: length) == expected)
    }

    /// 同じ絵のままとしているどのページも、動きが終わった時の絵と次のページへ替わる直前の絵が同じ (書き出しは、動きが終わった後のコマを描き直さずに使い回す)
    @Test func pagesStandStillAfterMotionFinishes() async throws {
        registerRecapFonts()
        let pages = recapVideoPages(recapPages: try await sampleRecapPages(photoCount: 3_482, rewriteEvaluation: { $0 }, yearCommentText: sampleRecapYearComment, placeName: { $0 }), includesPlacesAndPeople: true)
        #expect(pages.allSatisfy { $0.isStillAfterMotion })
        let tuning = RecapTuning.standard
        for pageIndex in pages.indices {
            let images = try [recapMotionFinishedSeconds(tuning: tuning), tuning.pageDurationSeconds - 0.01].map { elapsedSeconds in
                try #require(
                    renderRecapImage(
                        content: RecapFrameView(
                            pages: pages,
                            position: RecapPlaybackPosition(pageIndex: pageIndex, fromPageIndex: pageIndex == 0 ? nil : pageIndex - 1, elapsedSeconds: elapsedSeconds),
                            tuning: tuning,
                            size: CGSize(width: 270, height: 480)
                        ),
                        pixelWidth: 270,
                        pixelHeight: 480
                    )?.dataProvider?.data as Data?
                )
            }
            #expect(images[0] == images[1], "ページ \(pageIndex + 1)")
        }
    }

    /// 入力がずっと受け取らない時は、stallLimit を過ぎたところで止まったことと止まった入力を投げ、待ち続けない (issue #123)
    @Test func neverAcceptingInputThrowsStalledAfterLimit() async {
        let start = ContinuousClock.now
        await #expect(throws: RecapVideoError.inputStalled(input: .video)) {
            try await appendRecapVideoSample(input: .video, progress: RecapVideoAppendProgress(), retryInterval: .milliseconds(1), stallLimit: .milliseconds(200)) { false }
        }
        let elapsed = ContinuousClock.now - start
        #expect(elapsed >= .milliseconds(200))
        #expect(elapsed < .seconds(5))
    }

    /// 試し直す間隔が stallLimit より長くても、stallLimit を過ぎたところで止まったことを投げ、間隔の分だけ待ち続けない
    @Test func retryIntervalLongerThanStallLimitStillThrowsAfterLimit() async {
        let start = ContinuousClock.now
        await #expect(throws: RecapVideoError.inputStalled(input: .audio)) {
            try await appendRecapVideoSample(input: .audio, progress: RecapVideoAppendProgress(), retryInterval: .seconds(60), stallLimit: .milliseconds(200)) { false }
        }
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    /// 入力が受け取るまで試し直し、受け取った時刻を記録する
    @Test func retriesUntilInputAccepts() async throws {
        let progress = RecapVideoAppendProgress()
        let createdAt = progress.lastAppendedAt
        var attemptCount = 0
        try await appendRecapVideoSample(input: .audio, progress: progress, retryInterval: .milliseconds(1), stallLimit: .seconds(10)) {
            attemptCount += 1
            return attemptCount == 3
        }
        #expect(attemptCount == 3)
        #expect(progress.lastAppendedAt > createdAt)
    }

    /// 片方の入力が stallLimit より長く待っても、その間にもう片方の入力が受け取り続けていれば、止まったとみなさない (音の入力は、映像が追いつくまで受け取らない)
    @Test func waitingInputIsNotStalledWhileOtherInputAccepts() async throws {
        let progress = RecapVideoAppendProgress()
        let otherInput = Task {
            while !Task.isCancelled {
                progress.recordAppend()
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        defer { otherInput.cancel() }
        let start = ContinuousClock.now
        // 1 秒: 並行して動く書き出しのテストが MainActor を占める時間 (1 コマを描く間。1 ミリ秒未満) より十分長くし、記録の間隔 20 ミリ秒で誤って止まったとみなさないようにする
        try await appendRecapVideoSample(input: .audio, progress: progress, retryInterval: .milliseconds(1), stallLimit: .seconds(1)) {
            ContinuousClock.now - start >= .milliseconds(2_500)
        }
    }

    /// 入力に足す処理が投げたエラー (writer の失敗) は、止まったことに替えずにそのまま投げる
    @Test func appendErrorIsThrownAsIs() async {
        await #expect(throws: RecapVideoError.writeFailed) {
            try await appendRecapVideoSample(input: .video, progress: RecapVideoAppendProgress(), retryInterval: .milliseconds(1), stallLimit: .seconds(10)) { throw RecapVideoError.writeFailed }
        }
    }
}
