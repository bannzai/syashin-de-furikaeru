import SwiftUI

/// AI が写真を選ぶのを待つ間の画面に描く、写真の束の 1 枚 (角の丸い四角)。ずれは束の四角の 1 辺を 1 とした割合
nonisolated struct RecapWaitingCard: Equatable, Sendable {
    /// 四角の色
    let color: RecapColor
    /// 束の真ん中からの横のずれ (右が正)
    let offsetX: Double
    /// 束の真ん中からの縦のずれ (下が正)
    let offsetY: Double
    /// 傾き (度。時計回りが正)
    let rotationDegrees: Double
    /// 濃さ (0〜1)
    let opacity: Double
}

/// 束に重なって止まっている四角の、上から順の置き方 (横のずれ, 縦のずれ, 傾き)。
/// 3 枚: 束に見える最少の枚数。ずれと傾きは、下の四角の角が上の四角の後ろから少しずつ見える見当
private nonisolated let recapWaitingRestingPoses: [(offsetX: Double, offsetY: Double, rotationDegrees: Double)] = [
    (0, 0, -6),
    (0.06, 0.05, 5),
    (0.12, 0.1, 14),
]

/// めくる間隔のうち、四角が動いている割合。0.6: 残りの間は止まって見せ、1 枚ずつめくっていることが分かる見当
private nonisolated let recapWaitingFlipMotionRatio = 0.6

/// 待つ間の画面と最初の画面の写真の束と枠に塗る色。写真の色のうち、地の黄緑と同じ色を除く (地に溶けて見えなくなるため)
nonisolated let recapWaitingPalette = RecapColor.photoPlaceholders.filter { $0 != .lime }

/// 評価した枚数 evaluatedCount と候補の枚数 candidateCount から、待つ間の画面に描く進み具合 (0〜1)。候補の枚数がまだ決まっていない (0 以下) 時は 0
nonisolated func recapWaitingProgress(evaluatedCount: Int, candidateCount: Int) -> Double {
    guard candidateCount > 0 else { return 0 }
    return min(max(Double(evaluatedCount) / Double(candidateCount), 0), 1)
}

/// 進み具合 progress (0〜1) の時に、slotCount 個の枠のうち色で埋める枠の数。0 で 0 個、1 で slotCount 個 (途中は切り捨て。全部を埋めるのは評価が終わった時だけにするため)
nonisolated func recapWaitingFilledSlotCount(progress: Double, slotCount: Int) -> Int {
    Int((Double(max(slotCount, 0)) * min(max(progress, 0), 1)).rounded(.down))
}

/// 待つ間の画面の写真の束を、下に描く四角から順に返す。いちばん上の四角が右上へめくれて飛んでいき、下の四角が 1 つずつ上の位置へ寄り、いちばん下に次の四角が現れる。
/// めくった回数は、動きを控える設定 (reducesMotion) の時は埋めた枠の数 filledSlotCount にし、四角を動かさず色だけを進み具合に合わせて替える。そうでない時は経過の秒数 elapsedSeconds を 1 枚めくる秒数 flipSeconds で割って決める (flipSeconds が 0 以下の時はめくらない)
nonisolated func recapWaitingCards(elapsedSeconds: Double, flipSeconds: Double, filledSlotCount: Int, reducesMotion: Bool) -> [RecapWaitingCard] {
    let flipCount = reducesMotion ? Double(max(filledSlotCount, 0)) : flipSeconds > 0 ? max(elapsedSeconds, 0) / flipSeconds : 0
    let flippedCount = Int(flipCount.rounded(.down))
    let motion = reducesMotion ? 0 : recapTransitionProgress(elapsedSeconds: flipCount - Double(flippedCount), transitionSeconds: recapWaitingFlipMotionRatio)
    // depth 0 がいちばん上 (めくれる四角)、depth が restingPoses.count の四角はいちばん下に現れる四角
    return (0...recapWaitingRestingPoses.count).reversed().map { depth in
        let color = recapWaitingPalette[(flippedCount + depth) % recapWaitingPalette.count]
        guard depth > 0 else {
            let top = recapWaitingRestingPoses[0]
            // 1.4・-0.35・40: 束の右上の外まで傾きながら飛んでいく見当
            return RecapWaitingCard(
                color: color,
                offsetX: top.offsetX + motion * 1.4,
                offsetY: top.offsetY - motion * 0.35,
                rotationDegrees: top.rotationDegrees + motion * 40,
                opacity: 1 - motion
            )
        }
        let from = recapWaitingRestingPoses[min(depth, recapWaitingRestingPoses.count - 1)]
        let to = recapWaitingRestingPoses[depth - 1]
        return RecapWaitingCard(
            color: color,
            offsetX: from.offsetX + (to.offsetX - from.offsetX) * motion,
            offsetY: from.offsetY + (to.offsetY - from.offsetY) * motion,
            rotationDegrees: from.rotationDegrees + (to.rotationDegrees - from.rotationDegrees) * motion,
            opacity: depth == recapWaitingRestingPoses.count ? motion : 1
        )
    }
}

/// 待つ間の画面に出す文のうち、経過の秒数 elapsedSeconds の時に出す文の番号 (messageCount 個を messageSeconds 秒ごとに順に替え、最後の次は最初に戻る。messageSeconds が 0 以下の時は最初の文のまま)
nonisolated func recapWaitingMessageIndex(elapsedSeconds: Double, messageSeconds: Double, messageCount: Int) -> Int {
    guard messageCount > 0 else { return 0 }
    guard messageSeconds > 0 else { return 0 }
    return Int((max(elapsedSeconds, 0) / messageSeconds).rounded(.down)) % messageCount
}

/// 待つ間の画面に順に出す文。今何をしているかを伝える
nonisolated let recapWaitingMessages: [LocalizedStringResource] = [
    // ja: 今年のベストショットを探しています
    "Looking for this year's best shots",
    // ja: 1 月から 12 月までめくっています
    "Flipping through January to December",
    // ja: AI に遠慮なく講評してもらっています
    "Asking the AI for an honest comment",
    // ja: 賞をあげる写真を選んでいます
    "Choosing which photos win an award",
]

/// 写真の束 cards (下に描く四角から順) を、1 辺 side ポイントの角の丸い四角で重ねて描く。待つ間の画面と最初の画面 (RecapHomeHero) の束に使う
struct RecapWaitingCardStack: View {
    /// 下に描く四角から順の束
    let cards: [RecapWaitingCard]
    /// 四角の 1 辺 (ポイント)
    let side: CGFloat

    /// cards の順に四角を重ね、ずれを side 倍して置く
    var body: some View {
        ZStack {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                // 0.24: モックの写真の四角の角の丸み (22 / 92) に近い割合
                RoundedRectangle(cornerRadius: side * 0.24)
                    .fill(card.color.color)
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(card.rotationDegrees))
                    .offset(x: card.offsetX * side, y: card.offsetY * side)
                    .opacity(card.opacity)
            }
        }
    }
}

/// AI が写真を選ぶのを待つ間の画面の絵。渡した値 (経過の秒数 elapsedSeconds・めくる秒数 flipSeconds・文を出す秒数 messageSeconds・進み具合 progress (0〜1)・枠の数 slotCount・動きを控えるか reducesMotion) だけで決まり、同じ値を渡せば同じ絵になる (単体テストと画像の書き出しで確かめるため)。
/// 上から、見出し・めくられていく写真の束・進み具合に合わせて色で埋まる slotCount 個の枠 (1 年の 12 選の数)・入れ替わる文を描く。枚数の数字は出さない。「やめる」は呼び出し側が下に置く
struct RecapWaitingContent: View {
    /// 待ち始めてからの秒数
    let elapsedSeconds: Double
    /// 束のいちばん上の四角を 1 枚めくってから次をめくるまでの秒数 (RecapTuning.waitingFlipSeconds)
    let flipSeconds: Double
    /// 文を 1 つ出しておく秒数 (RecapTuning.waitingMessageSeconds)
    let messageSeconds: Double
    /// 評価の進み具合 (0〜1)
    let progress: Double
    /// 進み具合を見せる枠の数
    let slotCount: Int
    /// 端末の「視差効果を減らす」の設定が入っているか
    let reducesMotion: Bool

    /// 見出し・写真の束・枠・文を縦に並べる。束が空いた高さいっぱいに広がる
    var body: some View {
        let filledSlotCount = recapWaitingFilledSlotCount(progress: progress, slotCount: slotCount)
        // 20: 見出し・束・枠・文を別のまとまりに見せる間隔の見当
        VStack(alignment: .leading, spacing: 20) {
            // ja: AI が写真を選んでいます
            Text("AI is picking your photos")
                // 26: モックのページの見出しの大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 26, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { geometry in
                RecapWaitingCardStack(
                    cards: recapWaitingCards(elapsedSeconds: elapsedSeconds, flipSeconds: flipSeconds, filledSlotCount: filledSlotCount, reducesMotion: reducesMotion),
                    // 0.62: 束が右上へ飛んでいく分と、傾いた四角の角がはみ出す分を残した大きさの見当
                    side: min(geometry.size.width, geometry.size.height) * 0.62
                )
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            // 160: 小さい画面で大きな文字の時も束が見える最小の高さの見当
            .frame(minHeight: 160)
            .accessibilityElement()
            // ja: AI が写真を選んでいます
            .accessibilityLabel(Text("AI is picking your photos"))
            .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
            .accessibilityIdentifier("recap_evaluation_progress")
            slots(filledSlotCount: filledSlotCount)
            Text(recapWaitingMessages[recapWaitingMessageIndex(elapsedSeconds: elapsedSeconds, messageSeconds: messageSeconds, messageCount: recapWaitingMessages.count)])
                // 18: モックの 12 選のページの一文と同じ大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 18, relativeTo: .headline))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("recap_waiting_message")
        }
        .foregroundStyle(RecapColor.ink.color)
    }

    /// slotCount 個の枠を 1 列の半分ずつ 2 段に並べ、filledSlotCount 個を写真の色で埋める。埋まっていない枠は黒の縁だけを描く
    private func slots(filledSlotCount: Int) -> some View {
        // 2: 12 個を 6 個ずつに分け、小さい画面でも枠が細くなりすぎない段の数
        let columnCount = max((slotCount + 1) / 2, 1)
        // 8: モックの 12 選の写真の間隔
        return Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(0..<columnCount, id: \.self) { column in
                        let index = row * columnCount + column
                        // 8: 幅 40 ポイントほどの枠で、束の四角と同じく角の丸い四角に見える丸み
                        RoundedRectangle(cornerRadius: 8)
                            .fill(index < filledSlotCount ? recapWaitingPalette[index % recapWaitingPalette.count].color : .clear)
                            // 2: モックのボタンの縁の太さ
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(RecapColor.ink.color, lineWidth: index < filledSlotCount ? 0 : 2))
                            .aspectRatio(1, contentMode: .fit)
                            .opacity(index < slotCount ? 1 : 0)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// AI が写真を選ぶのを待つ間の画面。待ち始めてからの秒数を時計で数えて RecapWaitingContent に渡し、下に「やめる」を出す。
/// 端末の「視差効果を減らす」の設定が入っている時は、時計で四角を動かさない (文は入れ替える)
struct RecapWaitingView: View {
    /// 評価の進み具合 (0〜1)
    let progress: Double
    /// 進み具合を見せる枠の数
    let slotCount: Int
    /// 束のいちばん上の四角を 1 枚めくってから次をめくるまでの秒数 (RecapTuning.waitingFlipSeconds)
    let flipSeconds: Double
    /// 文を 1 つ出しておく秒数 (RecapTuning.waitingMessageSeconds)
    let messageSeconds: Double
    /// 「やめる」を出すか。評価が終わって振り返りを開く準備をしている間は出さない
    let canStop: Bool
    /// 「やめる」を押した時の処理
    let onStop: () -> Void
    /// 待ち始めた時刻
    @State private var startDate = Date.now
    /// 端末の「視差効果を減らす」の設定
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// 時計に合わせて絵を描き直し、下に小さな「やめる」を置く
    var body: some View {
        // 16: 絵と「やめる」の間隔の見当
        VStack(spacing: 16) {
            TimelineView(.animation) { context in
                RecapWaitingContent(
                    elapsedSeconds: context.date.timeIntervalSince(startDate),
                    flipSeconds: flipSeconds,
                    messageSeconds: messageSeconds,
                    progress: progress,
                    slotCount: slotCount,
                    reducesMotion: reducesMotion
                )
            }
            if canStop {
                Button(role: .cancel, action: onStop) {
                    // ja: やめる
                    Text("Stop")
                        // 14: 見出しと文より小さく、主役にしない大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: 14, relativeTo: .subheadline))
                        .foregroundStyle(RecapColor.ink.color)
                        // 20: 文字の左右の余白の見当。44: 押せる大きさの下限 (Human Interface Guidelines の 44 ポイント)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        // 2: モックのボタンの縁の太さ
                        .overlay(Capsule().strokeBorder(RecapColor.ink.color, lineWidth: 2))
                        .contentShape(Capsule())
                }
                .accessibilityIdentifier("recap_stop_evaluation")
            }
        }
    }
}
