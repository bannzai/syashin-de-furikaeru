import Testing

@testable import SyashinDeFurikaeru

/// AI が写真を選ぶのを待つ間の画面の絵を決める関数 (RecapWaitingView.swift) のテスト
struct RecapWaitingTests {
    /// 束のいちばん上の四角を 1 枚めくる秒数 (アプリが使う値)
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

    /// 12 個の枠は、進み具合 0 で 0 個、50% で 6 個、終わる手前で 11 個 (全部は埋めない)、100% で 12 個が埋まる。範囲の外の進み具合は 0〜12 個に収める
    @Test func filledSlotsFollowProgress() {
        #expect(recapWaitingFilledSlotCount(progress: 0, slotCount: 12) == 0)
        #expect(recapWaitingFilledSlotCount(progress: 0.5, slotCount: 12) == 6)
        #expect(recapWaitingFilledSlotCount(progress: 59.0 / 60, slotCount: 12) == 11)
        #expect(recapWaitingFilledSlotCount(progress: 1, slotCount: 12) == 12)
        #expect(recapWaitingFilledSlotCount(progress: 1.5, slotCount: 12) == 12)
        #expect(recapWaitingFilledSlotCount(progress: -0.5, slotCount: 12) == 0)
        #expect(recapWaitingFilledSlotCount(progress: 0.5, slotCount: 0) == 0)
    }

    /// 動かす時は、時間がたつといちばん上の四角が右上へ動いて薄くなり、いちばん下に次の四角が現れる
    @Test func topCardFliesAwayOverTime() {
        let resting = recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 0, reducesMotion: false)
        // めくる動きの途中 (動いている時間の半分)
        let flipping = recapWaitingCards(elapsedSeconds: flipSeconds * 0.3, flipSeconds: flipSeconds, filledSlotCount: 0, reducesMotion: false)

        // 描く順は下から。最後がいちばん上、最初がいちばん下に現れる四角
        #expect(resting.count == 4)
        #expect(resting.last?.opacity == 1)
        #expect(resting.first?.opacity == 0)
        #expect(flipping.last!.offsetX > resting.last!.offsetX)
        #expect(flipping.last!.offsetY < resting.last!.offsetY)
        #expect(flipping.last!.opacity < 1)
        #expect(flipping.first!.opacity > 0)
    }

    /// 1 枚めくり終えると、前に 2 枚目だった四角の色がいちばん上に来て、止まっている時の置き方に戻る (同じ動きを繰り返しながら、色が進んでいく)
    @Test func stackAdvancesAfterOneFlip() {
        let before = recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 0, reducesMotion: false)
        let after = recapWaitingCards(elapsedSeconds: flipSeconds, flipSeconds: flipSeconds, filledSlotCount: 0, reducesMotion: false)

        #expect(after.last?.color == before[before.count - 2].color)
        #expect(after.last?.color != before.last?.color)
        #expect(after.map(\.offsetX) == before.map(\.offsetX))
        #expect(after.map(\.rotationDegrees) == before.map(\.rotationDegrees))
    }

    /// 動きを控える設定の時は、時間がたっても四角は動かず同じ絵のまま。進み具合 (埋めた枠の数) が変わった時だけ、いちばん上の四角の色が替わる
    @Test func reducedMotionChangesOnlyWithProgress() {
        let start = recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 3, reducesMotion: true)

        #expect(recapWaitingCards(elapsedSeconds: flipSeconds * 0.3, flipSeconds: flipSeconds, filledSlotCount: 3, reducesMotion: true) == start)
        #expect(recapWaitingCards(elapsedSeconds: 100, flipSeconds: flipSeconds, filledSlotCount: 3, reducesMotion: true) == start)
        #expect(recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 4, reducesMotion: true).last?.color != start.last?.color)
        #expect(recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 4, reducesMotion: true).map(\.offsetX) == start.map(\.offsetX))
    }

    /// 束と枠の色は、地の黄緑を除いた写真の色で、何回めくっても黄緑の四角は出ない
    @Test func cardsNeverUseBackgroundLime() {
        #expect(!recapWaitingPalette.contains(.lime))
        #expect(recapWaitingPalette.count == RecapColor.photoPlaceholders.count - 1)
        for filledSlotCount in 0...12 {
            #expect(!recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: filledSlotCount, reducesMotion: true).contains { $0.color == .lime })
        }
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

    /// 開発者メニューで秒数を 0 にした時は、四角をめくらず最初の文のままにする (0 で割って止まらない)
    @Test func zeroSecondsKeepsFirstState() {
        #expect(recapWaitingCards(elapsedSeconds: 10, flipSeconds: 0, filledSlotCount: 0, reducesMotion: false) == recapWaitingCards(elapsedSeconds: 0, flipSeconds: flipSeconds, filledSlotCount: 0, reducesMotion: false))
        #expect(recapWaitingMessageIndex(elapsedSeconds: 10, messageSeconds: 0, messageCount: 4) == 0)
    }
}
