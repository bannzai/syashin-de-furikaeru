import CoreGraphics
import Foundation
import SwiftUI
import Synchronization
import Testing

@testable import SyashinDeFurikaeru

/// AI が写真を選ぶのを待つ間の画面の絵を決める関数 (RecapWaitingView.swift) のテスト
struct RecapWaitingTests {
    /// 流れる写真の速さを決める秒数 (アプリが使う値)
    private let flipSeconds = RecapTuning.standard.waitingFlipSeconds
    /// 文を 1 つ出しておく秒数 (アプリが使う値)
    private let messageSeconds = RecapTuning.standard.waitingMessageSeconds

    /// 進み具合は評価した枚数 / 候補の枚数で、候補の枚数がまだ決まっていない (0) 時は 0。候補の枚数を超えた値や負の値は 0〜1 に収める
    @Test func progressIsEvaluatedOverCandidates() {
        #expect(recapWaitingProgress(evaluatedCount: 0, candidateCount: 0) == 0)
        #expect(recapWaitingProgress(evaluatedCount: 0, candidateCount: 60) == 0)
        #expect(recapWaitingProgress(evaluatedCount: 30, candidateCount: 60) == 0.5)
        #expect(recapWaitingProgress(evaluatedCount: 60, candidateCount: 60) == 1)
        #expect(recapWaitingProgress(evaluatedCount: 61, candidateCount: 60) == 1)
        #expect(recapWaitingProgress(evaluatedCount: -1, candidateCount: 60) == 0)
    }

    /// 候補を渡し終え PCC を使えた時だけ「できた！」の締めを出して振り返りを開く。「やめる」を押した時と評価が取り消されて終わった時は、締めを出さず振り返りも開かない (nil。最初の画面へ戻る)。
    /// 「やめる」が押された後に評価が最後まで終わった (取り消しが間に合わなかった) 時も開かない
    @Test func waitingShowsFinishOnlyWhenEvaluationRanToTheEnd() {
        let finished = RecapEvaluationResult(end: .finished, unavailableReason: nil)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: finished, isStopped: false) == .finished)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: finished, isStopped: true) == nil)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: RecapEvaluationResult(end: .cancelled, unavailableReason: nil), isStopped: true) == nil)
        // 画面を離れて取り消された時 (「やめる」は押していない) も開かない
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: RecapEvaluationResult(end: .cancelled, unavailableReason: nil), isStopped: false) == nil)
    }

    /// 最後まで終えずに振り返りを開く時 (上限に達した・1 枚も評価できず通信できなかった・保存してある評価を読めなかった) は、締めを出さずに開く
    @Test func waitingOpensWithoutFinishWhenEvaluationDidNotComplete() {
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: RecapEvaluationResult(end: .quotaLimitReached(resetDate: nil), unavailableReason: .quotaLimitReached(resetDate: nil)), isStopped: false) == .opening)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: RecapEvaluationResult(end: .finished, unavailableReason: .networkFailure), isStopped: false) == .opening)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: nil, isStopped: false) == .opening)
        #expect(recapWaitingPhaseAfterEvaluation(evaluationResult: nil, isStopped: true) == nil)
    }

    /// 動かす時は、写真が列ごとに右から左へ流れる (時間がたつと、同じ写真の横の位置が小さくなる)。列ごとに大きさと速さが違う
    @Test func cardsFlowRightToLeftWithVariedSizeAndSpeed() {
        let start = recapWaitingFlowCards(elapsedSeconds: 0, flipSeconds: flipSeconds, reducesMotion: false)
        let later = recapWaitingFlowCards(elapsedSeconds: 0.5, flipSeconds: flipSeconds, reducesMotion: false)
        #expect(start.count == later.count)
        #expect(start.count >= 8)
        let moved = zip(start, later).filter { $0.sequence == $1.sequence }.map { $1.centerX - $0.centerX }
        #expect(!moved.isEmpty)
        #expect(moved.allSatisfy { $0 < 0 })
        // 列ごとの速さが違う (同じ時間で動いた距離が 3 通り以上ある)
        #expect(Set(moved.map { ($0 * 10_000).rounded() }).count >= 3)
        // 大きさが 3 通り以上ある
        #expect(Set(start.map { ($0.side * 100).rounded() }).count >= 3)
    }

    /// 画面を横切り終えた写真は右の外へ戻り、次の番号 (別の写真) に替わる。番号はどの写真も重ならない
    @Test func cardsWrapAroundWithNewSequence() {
        // 流れる 1 周の時間より十分に長い時間 (60 秒)
        let start = recapWaitingFlowCards(elapsedSeconds: 0, flipSeconds: flipSeconds, reducesMotion: false)
        let later = recapWaitingFlowCards(elapsedSeconds: 60, flipSeconds: flipSeconds, reducesMotion: false)
        #expect(Set(start.map(\.sequence)).count == start.count)
        #expect(Set(later.map(\.sequence)).count == later.count)
        #expect(Set(later.map(\.sequence)).isDisjoint(with: start.map(\.sequence)))
        // 写真の真ん中の横の位置は、右の外 (1 + 描いた写真の端までの長さ) から、そこから 1 周 (間隔 × 列の枚数) 戻った所までに収まる。
        // 1.49・-0.72: いちばん大きい列 (1 辺 0.6、端までの長さ 0.6 × 1.15 × √2 / 2 ≒ 0.488、間隔 0.6 + 0.5、2 枚で 1 周 2.2) の右の端 1.488 と左の端 1.488 - 2.2 = -0.712 に、丸めの誤差の分を足した値
        #expect(later.allSatisfy { $0.centerX < 1.49 && $0.centerX > -0.72 })
    }

    /// 右の外へ戻った直後の写真は、大きくして傾けても画面の中に出ていない (画面の外から入ってくる)
    @Test func wrappedCardStartsOutsideScreen() throws {
        // 14.68 秒: いちばん大きい列 (真ん中の高さ 0.52、速さの倍率 0.21、1 周 2.2) の写真が右の外へ戻る 14.667 秒 (2.2 × 1.4 / 0.21) の直後
        let wrapped = try #require(
            recapWaitingFlowCards(elapsedSeconds: 14.68, flipSeconds: flipSeconds, reducesMotion: false)
                .filter { $0.centerY == 0.52 }
                .max { $0.centerX < $1.centerX }
        )
        // √2 / 2: どの向きに傾けても、四角の端は真ん中から 1 辺の √2 / 2 倍の内側にある。0.001: 戻ってから 0.013 秒に動く分と丸めの誤差の分
        #expect(wrapped.centerX - wrapped.side * 2.squareRoot() / 2 >= 1 - 0.001)
    }

    /// 動きを控える設定の時は、真ん中に 1 枚だけ止めて置き、flipSeconds ごとに次の写真に切り替わる (位置と大きさは変わらない)
    @Test func reducedMotionShowsOneCardSwitching() {
        let start = recapWaitingFlowCards(elapsedSeconds: 0, flipSeconds: flipSeconds, reducesMotion: true)
        let next = recapWaitingFlowCards(elapsedSeconds: flipSeconds, flipSeconds: flipSeconds, reducesMotion: true)
        #expect(start.count == 1)
        #expect(start == recapWaitingFlowCards(elapsedSeconds: flipSeconds - 0.01, flipSeconds: flipSeconds, reducesMotion: true))
        #expect(next.first?.sequence == 1)
        #expect(next.first?.centerX == start.first?.centerX)
        #expect(next.first?.side == start.first?.side)
    }

    /// 開発者メニューで秒数を 0 にした時は、写真を流さず (位置と番号が変わらない。傾きの揺れは続く) 切り替えず、最初の文のままにする (0 で割って止まらない)
    @Test func zeroSecondsKeepsFirstState() {
        #expect(
            recapWaitingFlowCards(elapsedSeconds: 10, flipSeconds: 0, reducesMotion: false).map { [$0.centerX, $0.centerY, $0.side, Double($0.sequence)] }
                == recapWaitingFlowCards(elapsedSeconds: 0, flipSeconds: 0, reducesMotion: false).map { [$0.centerX, $0.centerY, $0.side, Double($0.sequence)] }
        )
        #expect(recapWaitingFlowCards(elapsedSeconds: 10, flipSeconds: 0, reducesMotion: true).first?.sequence == 0)
        #expect(recapWaitingMessageIndex(elapsedSeconds: 10, messageSeconds: 0, messageCount: 4) == 0)
    }

    /// 満ちる面の縁は、進み具合 0 で描く場所の下の外 (何も塗らない)、50% で真ん中あたり、100% で上の外 (全部を塗る)。範囲の外の進み具合は 0〜1 に収める
    @Test func fillRisesWithProgress() {
        #expect(abs(recapWaitingFillTop(progress: 0, x: 0.3, elapsedSeconds: 1, reducesMotion: false) - (1 + recapWaitingFillOverflow)) < 1e-12)
        #expect(abs(recapWaitingFillTop(progress: -1, x: 0.3, elapsedSeconds: 1, reducesMotion: false) - (1 + recapWaitingFillOverflow)) < 1e-12)
        #expect(abs(recapWaitingFillTop(progress: 1, x: 0.3, elapsedSeconds: 1, reducesMotion: false) + recapWaitingFillOverflow) < 1e-12)
        #expect(abs(recapWaitingFillTop(progress: 2, x: 0.3, elapsedSeconds: 1, reducesMotion: false) + recapWaitingFillOverflow) < 1e-12)
        // 0.02: 波の揺れ (0.012) を含めた真ん中からのずれの上限
        #expect(abs(recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 1, reducesMotion: false) - 0.5) < 0.02)
        #expect(recapWaitingFillTop(progress: 0.75, x: 0.3, elapsedSeconds: 1, reducesMotion: false) < recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 1, reducesMotion: false))
    }

    /// 満ちる途中の縁は時間で波打ち、動きを控える設定の時は時間がたっても波が動かない
    @Test func fillWaveMovesOnlyWithMotion() {
        #expect(recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 0, reducesMotion: false) != recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 0.4, reducesMotion: false))
        #expect(recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 0, reducesMotion: true) == recapWaitingFillTop(progress: 0.5, x: 0.3, elapsedSeconds: 0.4, reducesMotion: true))
    }

    /// 見出しは、評価の間はゆっくり脈打ち、終わった瞬間は小さく (0 倍) から行き過ぎて (1 倍を超えて) 1 倍に戻る。動きを控える設定の時は 1 倍のまま
    @Test func headlineBouncesWhenFinished() {
        #expect(recapWaitingHeadlineScale(elapsedSeconds: 0.4, finishedElapsedSeconds: nil, reducesMotion: false) != 1)
        #expect(abs(recapWaitingHeadlineScale(elapsedSeconds: 0.4, finishedElapsedSeconds: nil, reducesMotion: false) - 1) <= 0.04)
        #expect(abs(recapWaitingHeadlineScale(elapsedSeconds: 3, finishedElapsedSeconds: 0, reducesMotion: false)) < 1e-12)
        #expect(recapWaitingHeadlineScale(elapsedSeconds: 3, finishedElapsedSeconds: 0.3, reducesMotion: false) > 1)
        #expect(recapWaitingHeadlineScale(elapsedSeconds: 3, finishedElapsedSeconds: 2, reducesMotion: false) == 1)
        #expect(recapWaitingHeadlineScale(elapsedSeconds: 0.4, finishedElapsedSeconds: nil, reducesMotion: true) == 1)
        #expect(recapWaitingHeadlineScale(elapsedSeconds: 3, finishedElapsedSeconds: 0, reducesMotion: true) == 1)
    }

    /// 流す写真の並びは新しく読んだ写真を後ろに足し、上限の枚数を超えた分は古い方から外す
    @Test func waitingImagesKeepLatest() {
        #expect(recapWaitingImages(image: 1, images: []) == [1])
        let full = Array(0..<recapWaitingImageLimit)
        #expect(recapWaitingImages(image: 99, images: Array(full.dropLast())) == Array(full.dropLast()) + [99])
        #expect(recapWaitingImages(image: 99, images: full) == Array(full.dropFirst()) + [99])
        #expect(recapWaitingImages(image: 99, images: full).count == recapWaitingImageLimit)
    }

    /// 読んだ写真が 0 枚の時は、全部のカードが色の四角で、色は番号を色の数で割った余り
    @Test func cardFillIsColorWithoutImages() {
        for sequence in 0..<20 {
            #expect(recapWaitingCardFill(sequence: sequence, imageCount: 0) == .color(index: sequence % recapWaitingPalette.count))
        }
    }

    /// 読んだ写真が 1 枚の時は、全部のカードが同じ写真にならず、色の四角と混ざる。写真は 4 列のどの列にも出る
    @Test func cardFillMixesColorsWithSingleImage() {
        let fills = (0..<20).map { recapWaitingCardFill(sequence: $0, imageCount: 1) }
        // 番号を 5 (recapWaitingMinimumCardKinds) で割った余りが 0 のカードだけが写真で、残りは番号を色の数で割った余りの色
        #expect((0..<20).filter { fills[$0] == .image(index: 0) } == [0, 5, 10, 15])
        #expect((0..<20).filter { $0 % 5 != 0 }.allSatisfy { fills[$0] == .color(index: $0 % recapWaitingPalette.count) })
        // 流れる写真の番号は 4 列で振るため、番号を 4 で割った余りが列の番号
        #expect(Set((0..<20).filter { fills[$0] == .image(index: 0) }.map { $0 % 4 }) == [0, 1, 2, 3])
    }

    /// 読んだ写真が 1〜4 枚の間は、流れているどの時点でも、同じ写真のカードは流す写真の半分以下。写真は 4 列のどの列にも出る
    @Test(arguments: 1...4) func cardFillSpreadsFewImages(imageCount: Int) {
        var lanesWithImage = Set<Double>()
        // 0〜60 秒を 0.5 秒ごと: 4 つの列がそれぞれ何周かする長さ
        for step in 0...120 {
            let cards = recapWaitingFlowCards(elapsedSeconds: Double(step) * 0.5, flipSeconds: flipSeconds, reducesMotion: false)
            let fills = cards.map { recapWaitingCardFill(sequence: $0.sequence, imageCount: imageCount) }
            #expect(Dictionary(grouping: fills.filter { !isColor($0) }) { $0 }.values.allSatisfy { $0.count <= cards.count / 2 })
            lanesWithImage.formUnion(zip(cards, fills).filter { !isColor($1) }.map { $0.0.centerY })
        }
        #expect(lanesWithImage.count == 4)
    }

    /// 読んだ写真が recapWaitingMinimumCardKinds 枚以上の時は、色の四角を混ぜず、番号を写真の枚数で割った余りの写真を描く
    @Test func cardFillUsesOnlyImagesWhenEnough() {
        #expect(recapWaitingCardFill(sequence: 4, imageCount: recapWaitingMinimumCardKinds) == .image(index: 4))
        #expect(recapWaitingCardFill(sequence: 5, imageCount: recapWaitingMinimumCardKinds) == .image(index: 0))
        #expect(recapWaitingCardFill(sequence: 29, imageCount: 12) == .image(index: 5))
        #expect((0..<100).allSatisfy { !isColor(recapWaitingCardFill(sequence: $0, imageCount: recapWaitingPreviewCount)) })
    }

    /// fill が色の四角か
    private func isColor(_ fill: RecapWaitingCardFill) -> Bool {
        if case .color = fill { true } else { false }
    }

    /// 先に読む写真は、スクリーンショットを除いた写真から、撮影日時の順に等間隔に選ぶ。写真が足りない時は全部、0 枚なら空
    @Test func previewIdentifiersAreEvenlySpacedByDate() {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        // 撮影日時と逆の順に並べた 24 枚。3 枚目ごと (2, 5, 8, …) がスクリーンショット
        let photos = (0..<24).reversed().map { index in
            LibraryPhoto(localIdentifier: "photo-\(index)", creationDate: start.addingTimeInterval(Double(index) * 86_400), isFavorite: false, isScreenshot: index % 3 == 2)
        }
        // スクリーンショットを除いた 16 枚 (0,1,3,4,6,7,9,10,12,13,15,16,18,19,21,22) から 3 枚を、3 つに分けた区間の真ん中で取る (16 枚の 2・8・13 番目)
        #expect(recapWaitingPreviewAssetLocalIdentifiers(photos: photos, count: 3, excludesScreenshots: true) == ["photo-3", "photo-12", "photo-19"])
        // スクリーンショットも含めた 24 枚から 3 枚 (24 枚の 4・12・20 番目。photo-20 はスクリーンショット)
        #expect(recapWaitingPreviewAssetLocalIdentifiers(photos: photos, count: 3, excludesScreenshots: false) == ["photo-4", "photo-12", "photo-20"])
        #expect(recapWaitingPreviewAssetLocalIdentifiers(photos: Array(photos.prefix(2)), count: 4, excludesScreenshots: false) == ["photo-22", "photo-23"])
        #expect(recapWaitingPreviewAssetLocalIdentifiers(photos: [], count: 4, excludesScreenshots: true).isEmpty)
        #expect(recapWaitingPreviewAssetLocalIdentifiers(photos: photos, count: 0, excludesScreenshots: true).isEmpty)
    }

    /// 先に読む写真は recapWaitingPreviewCount 枚を長辺 recapWaitingPreviewLongEdgePixels で読み、読めた写真だけを順に渡す
    @Test func previewImagesSkipUnreadablePhotos() async throws {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        let photos = (0..<100).map { index in
            LibraryPhoto(localIdentifier: "photo-\(index)", creationDate: start.addingTimeInterval(Double(index) * 3_600), isFavorite: false, isScreenshot: false)
        }
        let image = try #require(solidImage())
        let requests = Mutex<[(String, Int)]>([])
        let received = Mutex<Int>(0)
        await loadRecapWaitingPreviewImages(
            photos: photos,
            excludesScreenshots: true,
            loadThumbnail: { assetLocalIdentifier, longEdgePixels in
                requests.withLock { $0.append((assetLocalIdentifier, longEdgePixels)) }
                // 1 枚目は読めない写真
                guard requests.withLock({ $0.count }) > 1 else { throw CancellationError() }
                return image
            },
            onImage: { _ in received.withLock { $0 += 1 } }
        )
        #expect(requests.withLock { $0.map(\.0) } == recapWaitingPreviewAssetLocalIdentifiers(photos: photos, count: recapWaitingPreviewCount, excludesScreenshots: true))
        #expect(requests.withLock { $0.allSatisfy { $0.1 == recapWaitingPreviewLongEdgePixels } })
        #expect(received.withLock { $0 } == recapWaitingPreviewCount - 1)
    }

    /// 取り消した後は、残りの写真を読まず、写真も渡さない
    @Test func previewImagesStopWhenCancelled() async throws {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        let photos = (0..<100).map { index in
            LibraryPhoto(localIdentifier: "photo-\(index)", creationDate: start.addingTimeInterval(Double(index) * 3_600), isFavorite: false, isScreenshot: false)
        }
        let image = try #require(solidImage())
        let requestCount = Mutex<Int>(0)
        let received = Mutex<Int>(0)
        await Task {
            await loadRecapWaitingPreviewImages(
                photos: photos,
                excludesScreenshots: true,
                loadThumbnail: { _, _ in
                    // 2 枚目を読んでいる間に取り消す
                    if requestCount.withLock({ count in
                        count += 1
                        return count
                    }) == 2 {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                    return image
                },
                onImage: { _ in received.withLock { $0 += 1 } }
            )
        }
        .value
        #expect(requestCount.withLock { $0 } == 2)
        #expect(received.withLock { $0 } == 1)
    }

    /// 評価のタスクを取り消すと (「やめる」)、評価が止まり終わるのを待たずに、待つ間の写真を読むタスクも取り消す
    @MainActor @Test func evaluationTaskCancelsPreviewWhenCancelled() async throws {
        let preview = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        let evaluation = recapEvaluationTask(previewTask: preview) {
            // 取り消しに気づかず動き続ける評価の代わり。待つ間の写真を読むタスクが取り消されるまで待ち、取り消されたかを返す
            // 5 秒: 取り消しは即座に届くため、届かない時だけ待ち切る長さで、CI の runner の遅さにも余裕を持たせる
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while !preview.isCancelled && ContinuousClock.now < deadline {
                await Task.yield()
            }
            return preview.isCancelled
        }
        evaluation.cancel()
        #expect(try await evaluation.value)
    }

    /// 評価が終わるまでは待つ間の写真を読み続け、評価が値を返した時と投げた時に読むのをやめる
    @MainActor @Test func evaluationTaskCancelsPreviewWhenFinished() async throws {
        let returningPreview = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        #expect(try await !recapEvaluationTask(previewTask: returningPreview) { returningPreview.isCancelled }.value)
        #expect(returningPreview.isCancelled)

        let throwingPreview = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        await #expect(throws: CancellationError.self) {
            try await recapEvaluationTask(previewTask: throwingPreview) { () throws -> Bool in throw CancellationError() }.value
        }
        #expect(throwingPreview.isCancelled)
    }

    /// 1x1 の塗りつぶした画像 (読み込んだ写真の代わり)
    private func solidImage() -> CGImage? {
        CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    /// 写真の色は、地の黄緑を除いた写真の色
    @Test func paletteExcludesBackgroundLime() {
        #expect(!recapWaitingPalette.contains(.lime))
        #expect(recapWaitingPalette.count == RecapColor.photoPlaceholders.count - 1)
    }

    /// 文は messageSeconds 秒ごとに次の文へ替わり、最後の次は最初に戻る
    @Test func messagesRotate() {
        #expect(recapWaitingMessageIndex(elapsedSeconds: 0, messageSeconds: messageSeconds, messageCount: 4) == 0)
        #expect(recapWaitingMessageIndex(elapsedSeconds: messageSeconds - 0.01, messageSeconds: messageSeconds, messageCount: 4) == 0)
        #expect(recapWaitingMessageIndex(elapsedSeconds: messageSeconds, messageSeconds: messageSeconds, messageCount: 4) == 1)
        #expect(recapWaitingMessageIndex(elapsedSeconds: messageSeconds * 4, messageSeconds: messageSeconds, messageCount: 4) == 0)
        #expect(recapWaitingMessageIndex(elapsedSeconds: 5, messageSeconds: messageSeconds, messageCount: 0) == 0)
        #expect(recapWaitingMessages.count == 4)
    }
}

/// 最初の画面の現れる動きを決める関数 (RootView.swift) のテスト
struct RecapHomeLaunchTests {
    /// 束の四角は、画面が出た直前は見えず、下の四角から 1 枚ずつ上の外から落ちてきて、積み終えた後は積んだ置き方の近くで揺れる
    @Test func heroCardsDropOneByOneThenSway() {
        let hidden = recapHomeHeroCards(elapsedSeconds: 0, reducesMotion: false)
        #expect(hidden.count == 3)
        #expect(hidden.allSatisfy { $0.opacity == 0 })
        // 0.4 秒: いちばん下の四角だけが落ち始めている
        let first = recapHomeHeroCards(elapsedSeconds: 0.4, reducesMotion: false)
        #expect(first.map(\.opacity) == [1, 0, 0])
        #expect(first[0].offsetY < 0)
        // 2 秒: 全部が積まれ、縦のずれは積んだ置き方 (0 〜 0.1) のまま
        let stacked = recapHomeHeroCards(elapsedSeconds: 2, reducesMotion: false)
        #expect(stacked.allSatisfy { $0.opacity == 1 })
        #expect(stacked.map(\.offsetY) == [0.1, 0.05, 0])
        // 揺れる: 時間がたつと傾きが変わる
        #expect(recapHomeHeroCards(elapsedSeconds: 3, reducesMotion: false).map(\.rotationDegrees) != stacked.map(\.rotationDegrees))
    }

    /// 動きを控える設定の時は、初めから積み終えた形で、時間がたっても変わらない
    @Test func heroCardsStayStillWithReducedMotion() {
        let start = recapHomeHeroCards(elapsedSeconds: 0, reducesMotion: true)
        #expect(start.allSatisfy { $0.opacity == 1 })
        #expect(start.map(\.offsetY) == [0.1, 0.05, 0])
        #expect(recapHomeHeroCards(elapsedSeconds: 5, reducesMotion: true) == start)
        #expect(!start.contains { $0.color == .lime })
    }

    /// 年の数字は year - 26 から数え上がり、0.9 秒で year に着いてそのまま。途中で year を超えない。動きを控える時は初めから year
    @Test func yearCountsUp() {
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 0, reducesMotion: false) == 2000)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 0.45, reducesMotion: false) > 2000)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 0.45, reducesMotion: false) < 2026)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 0.9, reducesMotion: false) == 2026)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 10, reducesMotion: false) == 2026)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: -1, reducesMotion: false) == 2000)
        #expect(recapHomeLaunchYear(year: 2026, elapsedSeconds: 0, reducesMotion: true) == 2026)
    }

    /// 「振り返りを見る」は初めから 0.9 倍で見えていて (押せる)、1 秒から弾んで 1 倍を超え、脈打ってから 1 倍で止まる。動きを控える時は 1 倍のまま
    @Test func buttonAppearsWithBounceAndPulse() {
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 0, reducesMotion: false) == 0.9)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 0.99, reducesMotion: false) == 0.9)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 1.2, reducesMotion: false) > 1)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 1.3 + 1 / 6, reducesMotion: false) > 1)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: recapHomeLaunchButtonMotionSeconds, reducesMotion: false) == 1)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 10, reducesMotion: false) == 1)
        #expect(recapHomeLaunchButtonScale(elapsedSeconds: 0, reducesMotion: true) == 1)
    }

    /// 最初の画面の動きは、アプリが前に出た (active) 時に数え始め、起動の途中 (inactive) と裏 (background) では数え始めない。一度数え始めたら、裏へ回って戻っても数え直さない
    @Test func launchMotionStartsWhenSceneBecomesActive() {
        let started = Date(timeIntervalSince1970: 100)
        let now = Date(timeIntervalSince1970: 200)
        #expect(recapHomeLaunchStartDate(current: nil, scenePhase: .inactive, now: now) == nil)
        #expect(recapHomeLaunchStartDate(current: nil, scenePhase: .background, now: now) == nil)
        #expect(recapHomeLaunchStartDate(current: nil, scenePhase: .active, now: now) == now)
        #expect(recapHomeLaunchStartDate(current: started, scenePhase: .active, now: now) == started)
        #expect(recapHomeLaunchStartDate(current: started, scenePhase: .background, now: now) == started)
    }

    /// 行き過ぎる動きの進み具合は、0 で 0、1 で 1、途中で 1 を少し (約 10%) 超える。範囲の外は 0〜1 に収める
    @Test func easeOutBackOvershoots() {
        #expect(abs(recapEaseOutBack(progress: 0)) < 1e-12)
        #expect(abs(recapEaseOutBack(progress: 1) - 1) < 1e-12)
        #expect(recapEaseOutBack(progress: 0.6) > 1)
        #expect(recapEaseOutBack(progress: 0.6) < 1.11)
        #expect(abs(recapEaseOutBack(progress: -1)) < 1e-12)
        #expect(abs(recapEaseOutBack(progress: 2) - 1) < 1e-12)
    }
}
