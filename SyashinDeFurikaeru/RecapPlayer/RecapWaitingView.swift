import CoreGraphics
import SwiftUI

/// 写真の束と流れる写真に塗る色。写真の色のうち、地の黄緑と同じ色を除く (地に溶けて見えなくなるため)
nonisolated let recapWaitingPalette = RecapColor.photoPlaceholders.filter { $0 != .lime }

/// 評価を最後まで終えてから振り返りを開くまでに、待つ間の画面の「できた！」の締めの動きを見せる秒数。
/// 0.9: 見出しが弾んで現れ (その半分の 0.45 秒)、止まった「できた！」を読める見当
nonisolated let recapWaitingFinishSeconds = 0.9

/// 待つ間の画面に流す写真の数の上限。24: 4 つの列に流れる写真が、画面を 1 周する間に同じ写真へ戻らない数の見当 (列ごとに 2〜3 枚 × 4 列 × 2 周)。
/// 候補の画像は評価が覚えている画像 (PhotoMemory) と同じものを指すため並びのためにメモリはほとんど増えず、増えるのは先に読む小さい写真 (recapWaitingPreviewCount 枚) の分だけ
nonisolated let recapWaitingImageLimit = 24

/// 評価を始めた時に、待つ間の画面のためだけに先に読む写真の枚数。
/// 12: 流す写真 8 枚 (4 列 × 2 枚) より多く、8 の倍数でない数 (流れる写真の番号は 4 列で振るため、8 の倍数枚だと同じ位置のカードにいつも同じ写真が来る)。
/// 4 の倍数のため 1 枚の写真は決まった列にだけ出るが、列ごとに 3 枚が順に入れ替わり、4 列が同時に違う写真を出す (20,000 枚の組での実測で 2 秒後に 7 種類。issue #94 の PR)。
/// recapWaitingImageLimit より少なく、候補の画像が届くと古い方から入れ替わる
nonisolated let recapWaitingPreviewCount = 12

/// 待つ間の画面のために先に読む写真の長辺 (ピクセル)。
/// 512: いちばん大きい列の写真 (流す場所の幅の 0.6 × 1.15 倍。幅 393 ポイントの 3 倍の画素で約 810 ピクセル) の 6 割ほどで、流れている写真ならぼやけが目立たない見当。読む画素を PCC に渡す画像 (長辺 1024) の 4 分の 1 にする
nonisolated let recapWaitingPreviewLongEdgePixels = 512

/// photos (振り返る年の写真) から、待つ間の画面のために先に読む写真の識別子を、撮影日時の順に等間隔に count 枚返す (1 年の色々な時期の写真を流すため)。
/// excludesScreenshots が true ならスクリーンショットを除く。写真が count 枚に満たない時は全部を返す
nonisolated func recapWaitingPreviewAssetLocalIdentifiers(photos: [LibraryPhoto], count: Int, excludesScreenshots: Bool) -> [String] {
    evenlySpaced(
        photos: photos.filter { !(excludesScreenshots && $0.isScreenshot) }.sorted { ($0.creationDate, $0.localIdentifier) < ($1.creationDate, $1.localIdentifier) },
        count: count
    )
    .map(\.localIdentifier)
}

/// operation (評価) を動かすタスクを作って返す。operation が終わった時 (値を返した時と投げた時) と、返したタスクが取り消された時 (「やめる」) に、
/// 待つ間の写真を読む previewTask を取り消す。取り消された時は、operation が止まり終わるのを待たずに previewTask を取り消す
func recapEvaluationTask<Success: Sendable>(previewTask: Task<Void, Never>, operation: @escaping @MainActor () async throws -> Success) -> Task<Success, any Error> {
    Task {
        defer { previewTask.cancel() }
        return try await withTaskCancellationHandler(operation: operation) {
            previewTask.cancel()
        }
    }
}

/// photos から recapWaitingPreviewAssetLocalIdentifiers で選んだ recapWaitingPreviewCount 枚を、1 枚ずつ長辺 recapWaitingPreviewLongEdgePixels で loadThumbnail (写真の縮めた画像を読む関数) で読み、読めた写真ごとに onImage に渡す。
/// 読めない写真は飛ばす。取り消された後は、残りの写真を読まず onImage も呼ばない。読んだ写真は onImage に渡すだけで、保存せず端末の外へ送らない。
/// @concurrent: 年の写真 (2 万枚ほど) を撮影日時で並べる計算を、呼んだ側 (振り返りを開く画面、MainActor) で動かすと待つ間の画面の動きが止まるため
@concurrent nonisolated func loadRecapWaitingPreviewImages(
    photos: [LibraryPhoto],
    excludesScreenshots: Bool,
    loadThumbnail: @Sendable (String, Int) async throws -> CGImage,
    onImage: @Sendable (CGImage) async -> Void
) async {
    for assetLocalIdentifier in recapWaitingPreviewAssetLocalIdentifiers(photos: photos, count: recapWaitingPreviewCount, excludesScreenshots: excludesScreenshots) {
        guard !Task.isCancelled else { return }
        guard let image = try? await loadThumbnail(assetLocalIdentifier, recapWaitingPreviewLongEdgePixels), !Task.isCancelled else { continue }
        await onImage(image)
    }
}

/// 流れる写真に、写真が少ない間も色の四角を混ぜて数える中身の種類の数。読んだ写真がこれより少ない間は、足りない種類を色の四角にする。
/// 5: 写真が 1 枚の時も、その写真が出るのを流す写真 8 枚のうちほぼ 2 枚以下 (多くて 4 枚) に抑え、4 列のどの列にも出す数。
/// 4 の約数・倍数だと、流れる写真の番号を 4 列で振るため、写真が決まった列にしか出ない
nonisolated let recapWaitingMinimumCardKinds = 5

/// 流れる写真 1 枚に描く中身
nonisolated enum RecapWaitingCardFill: Hashable, Sendable {
    /// 読んだ写真の並びの index 番目の写真
    case image(index: Int)
    /// recapWaitingPalette の index 番目の色の四角
    case color(index: Int)
}

/// 何枚目に流れてきた写真か sequence (0 以上) のカードに、読んだ写真が imageCount 枚ある時に描く中身を返す。
/// sequence を max(imageCount, recapWaitingMinimumCardKinds) で割った余りが imageCount 未満ならその番号の写真、そうでなければ sequence を色の数で割った余りの色の四角
nonisolated func recapWaitingCardFill(sequence: Int, imageCount: Int) -> RecapWaitingCardFill {
    let slot = sequence % max(imageCount, recapWaitingMinimumCardKinds)
    return slot < imageCount ? .image(index: slot) : .color(index: sequence % recapWaitingPalette.count)
}

/// 待つ間の画面に流す写真の並び images に、新しく読んだ写真 image を足した並び。recapWaitingImageLimit 枚を超えた分は古い方から外す
nonisolated func recapWaitingImages<Image>(image: Image, images: [Image]) -> [Image] {
    Array((images + [image]).suffix(recapWaitingImageLimit))
}

/// 評価を終えた枚数 (PCC が評価を断った写真を含む) evaluatedCount と候補の枚数 candidateCount から、待つ間の画面に描く進み具合 (0〜1)。候補の枚数がまだ決まっていない (0 以下) 時は 0
nonisolated func recapWaitingProgress(evaluatedCount: Int, candidateCount: Int) -> Double {
    guard candidateCount > 0 else { return 0 }
    return min(max(Double(evaluatedCount) / Double(candidateCount), 0), 1)
}

/// 待つ間の画面を流れる写真 1 枚の置き方。位置と大きさは、写真を流す場所 (見出しより上) の幅と高さに対する割合
nonisolated struct RecapWaitingFlowCard: Equatable, Sendable {
    /// 写真の真ん中の横の位置 (流す場所の幅に対する割合。0 が左端、1 が右端。外に出ている時は 0 未満か 1 より大きい)
    let centerX: Double
    /// 写真の真ん中の縦の位置 (流す場所の高さに対する割合。0 が上端)
    let centerY: Double
    /// 写真の 1 辺 (流す場所の幅に対する割合)
    let side: Double
    /// 傾き (度。時計回りが正)
    let rotationDegrees: Double
    /// 何枚目に流れてきた写真か。読んだ写真の並びのどれを描くか、色の四角ならどの色を塗るかを、この番号で決める (recapWaitingCardFill)
    let sequence: Int
}

/// 写真が流れる列。縦の位置 centerY (流す場所の高さに対する割合)・写真の 1 辺 side (流す場所の幅に対する割合)・速さの倍率 speedFactor・傾き rotationDegrees。
/// 大きさ・速さ・傾きを列ごとに変え、同じ動きの繰り返しに見せない。小さい列を先に並べ、大きい写真を手前に描く。値はモックで並べた見当で、根拠になる実測は無い
private nonisolated let recapWaitingFlowLanes: [(centerY: Double, side: Double, speedFactor: Double, rotationDegrees: Double)] = [
    (0.3, 0.26, 0.53, 12),
    (0.8, 0.34, 0.42, -14),
    (0.15, 0.42, 0.3, -8),
    (0.52, 0.6, 0.21, 6),
]

/// 流れる写真の、列の中の写真と写真の間 (流す場所の幅に対する割合)。0.5: 同じ列の写真が重ならず、画面に 1〜2 枚ずつ見える見当
private nonisolated let recapWaitingFlowGap = 0.5

/// 経過の秒数 elapsedSeconds の時に、待つ間の画面を流れる写真を、奥に描く写真から順に返す。
/// 動きを控える設定 (reducesMotion) でない時は、写真が列ごとに右から左へ画面を横切る。1 枚が通り過ぎるたびに次の写真に替わり、大きさも少し変わる。
/// 列の速さは flipSeconds (RecapTuning.waitingFlipSeconds) で割って決め、flipSeconds が 0 以下の時は流さない。
/// 動きを控える設定の時は、真ん中に 1 枚を止めて置き、flipSeconds ごとに次の写真に切り替える (flipSeconds が 0 以下の時は切り替えない)
nonisolated func recapWaitingFlowCards(elapsedSeconds: Double, flipSeconds: Double, reducesMotion: Bool) -> [RecapWaitingFlowCard] {
    let elapsed = max(elapsedSeconds, 0)
    guard !reducesMotion else {
        // 0.5・0.7・-4: 流す場所の真ん中で、1 枚の写真が画面の主役に見える位置と大きさの見当
        return [RecapWaitingFlowCard(centerX: 0.5, centerY: 0.5, side: 0.7, rotationDegrees: -4, sequence: flipSeconds > 0 ? Int((elapsed / flipSeconds).rounded(.down)) : 0)]
    }
    return recapWaitingFlowLanes.enumerated().flatMap { laneIndex, lane in
        let spacing = lane.side + recapWaitingFlowGap
        // 描いた写真の真ん中から端までのいちばん遠い長さ。1.15: 写真を大きくするいちばん大きい倍率 (下の side)。√2 / 2: どの向きに傾けても、傾けた四角の端は真ん中から 1 辺の √2 / 2 倍の内側にある
        let margin = lane.side * 1.15 * 2.squareRoot() / 2
        // 画面の右の外 (1 + margin) から左の外 (-margin) までの長さ (1 + 2 × margin) を 1 周が覆う、列に並べておく写真の数。
        // 1 周がこの長さ以上あれば、左の外へ出た写真が右の外へ戻る時に画面の中で消えて見えず、戻った写真も画面の外から入ってくる
        let cardCount = Int(((1 + 2 * margin) / spacing).rounded(.up))
        let loopLength = Double(cardCount) * spacing
        let travel = flipSeconds > 0 ? elapsed * lane.speedFactor / flipSeconds : 0
        return (0..<cardCount).map { cardIndex in
            let position = travel + Double(cardIndex) * spacing
            let sequence = ((Int((position / loopLength).rounded(.down)) * cardCount + cardIndex) * recapWaitingFlowLanes.count) + laneIndex
            return RecapWaitingFlowCard(
                centerX: 1 + margin - position.truncatingRemainder(dividingBy: loopLength),
                centerY: lane.centerY,
                // 0.85〜1.15 倍: 通り過ぎるたびに大きさが変わったと分かり、列の大きさの違いは崩さない幅。0.618: 続く番号の倍率が近い値にならない、黄金比の小数の部分
                side: lane.side * (0.85 + 0.3 * (Double(sequence) * 0.618).truncatingRemainder(dividingBy: 1)),
                // 4 度・1.3: 流れながら少し揺れて見える幅と速さの見当
                rotationDegrees: lane.rotationDegrees + 4 * sin(elapsed * 1.3 + Double(cardIndex)),
                sequence: sequence
            )
        }
    }
}

/// 待つ間の画面の満ちる面を、描く場所 (RecapWaitingContent) の上と下へはみ出させる割合 (描く場所の高さに対する割合)。
/// 0.12: 描く場所はスクロールの中で、下の「やめる」と、上の時刻の帯を含まない (合わせて高さの 1 割ほど) ため、はみ出させて「やめる」の後ろと画面の上端まで塗る見当
nonisolated let recapWaitingFillOverflow = 0.12

/// 待つ間の画面の地を下から満たす色の面の、上の縁の高さ (描く場所の高さに対する割合。0 が上端、1 が下端)。
/// 進み具合 progress (0〜1) が 0 で下の外の端 (1 + recapWaitingFillOverflow。描く場所には何も塗らない)、1 で上の外の端 (-recapWaitingFillOverflow)。
/// 縁は横の位置 x (描く場所の幅に対する割合) と経過の秒数 elapsedSeconds で波打ち、満ちきった時と空の時は波打たない。動きを控える設定 (reducesMotion) の時は波を動かさない
nonisolated func recapWaitingFillTop(progress: Double, x: Double, elapsedSeconds: Double, reducesMotion: Bool) -> Double {
    let clamped = min(max(progress, 0), 1)
    return 1 + recapWaitingFillOverflow - clamped * (1 + recapWaitingFillOverflow * 2)
        // 0.012: 満ちていく面が水面のように見え、進み具合の高さを読み違えない揺れの大きさの見当。3・6: 波の速さと、幅に入る波の数の見当
        + (clamped > 0 && clamped < 1 ? 0.012 * sin(x * 6 * .pi + (reducesMotion ? 0 : elapsedSeconds * 3)) : 0)
}

/// 見出しの大きさの倍率。finishedElapsedSeconds が nil の間 (評価中と、評価を最後まで終えずに振り返りを開く間) は経過の秒数 elapsedSeconds でゆっくり脈打ち、評価を最後まで終えた後は終えてからの秒数 finishedElapsedSeconds で 0 から少し大きくなって 1 に戻る (弾んで現れる)。
/// 動きを控える設定 (reducesMotion) の時は 1 のまま
nonisolated func recapWaitingHeadlineScale(elapsedSeconds: Double, finishedElapsedSeconds: Double?, reducesMotion: Bool) -> Double {
    guard !reducesMotion else { return 1 }
    guard let finishedElapsedSeconds else {
        // 0.04・4: 読み込みが進んでいる気分が伝わり、文字は読みやすいままの脈の大きさと速さの見当
        return 1 + 0.04 * sin(max(elapsedSeconds, 0) * 4)
    }
    // 締めの動きの秒数 (recapWaitingFinishSeconds) の半分で弾み終え、残りの半分で止まった文字を読めるようにする
    return recapEaseOutBack(progress: min(max(finishedElapsedSeconds, 0) / (recapWaitingFinishSeconds / 2), 1))
}

/// progress (0〜1) を、終わりで少し行き過ぎてから戻る動きの進み具合にする (0 で 0、1 で 1。途中で 1 を少し超える)
nonisolated func recapEaseOutBack(progress: Double) -> Double {
    // 1.70158: よく使われる行き過ぎの大きさ (Robert Penner の easing の式の既定値。行き過ぎが約 10%)
    let overshoot = 1.70158
    let shifted = min(max(progress, 0), 1) - 1
    return 1 + (overshoot + 1) * shifted * shifted * shifted + overshoot * shifted * shifted
}

/// 待つ間の画面に順に出す文。今何をしているかを伝える
nonisolated let recapWaitingMessages: [LocalizedStringResource] = [
    // ja: 1 年のベストショットを探しています
    "Looking for the best shots of the year",
    // ja: 1 月から 12 月までめくっています
    "Flipping through January to December",
    // ja: 遠慮のない講評を練っています
    "Cooking up some brutally honest reviews",
    // ja: 賞をあげる写真を選んでいます
    "Choosing which photos win an award",
]

/// 待つ間の画面に出す文のうち、経過の秒数 elapsedSeconds の時に出す文の番号 (messageCount 個を messageSeconds 秒ごとに順に替え、最後の次は最初に戻る。messageSeconds が 0 以下の時は最初の文のまま)
nonisolated func recapWaitingMessageIndex(elapsedSeconds: Double, messageSeconds: Double, messageCount: Int) -> Int {
    guard messageCount > 0 else { return 0 }
    guard messageSeconds > 0 else { return 0 }
    return Int((max(elapsedSeconds, 0) / messageSeconds).rounded(.down)) % messageCount
}

/// AI が写真を選ぶのを待つ間の画面の絵。渡した値 (経過の秒数・終わってからの秒数・進み具合・読んだ写真・動きを控えるか) だけで決まり、同じ値を渡せば同じ絵になる (単体テストと画像の書き出しで確かめるため)。
/// 上に写真を流す場所、下に大きな見出しと入れ替わる文を並べ、後ろに黄緑の地を下から満たしていく桃色の面 (進み具合) を敷く。何枚中の何枚目かの数字と割合の文字は出さない。
/// 「やめる」は呼び出し側が下に置き、満ちる面はその後ろまで (描く場所の下の外まで) 塗る
struct RecapWaitingContent: View {
    /// 待ち始めてからの秒数
    let elapsedSeconds: Double
    /// 評価を最後まで終えてからの秒数。評価中と、最後まで終えずに振り返りを開く間は nil
    let finishedElapsedSeconds: Double?
    /// 流れる写真の速さと、動きを控える時に写真を切り替える秒数 (RecapTuning.waitingFlipSeconds)
    let flipSeconds: Double
    /// 文を 1 つ出しておく秒数 (RecapTuning.waitingMessageSeconds)
    let messageSeconds: Double
    /// 評価の進み具合 (0〜1)
    let progress: Double
    /// 振り返りを作る流れが読んだ写真 (新しい順でなくてよい)。recapWaitingMinimumCardKinds 枚より少ない間 (空の時を含む) は色の四角を混ぜて流す
    let images: [CGImage]
    /// 端末の「視差効果を減らす」の設定が入っているか
    let reducesMotion: Bool

    /// 写真を流す場所と見出しを縦に並べ、後ろに満ちていく面を敷く
    var body: some View {
        // 16: 流れる写真と見出しの間隔の見当
        VStack(spacing: 16) {
            GeometryReader { geometry in
                ForEach(Array(recapWaitingFlowCards(elapsedSeconds: elapsedSeconds, flipSeconds: flipSeconds, reducesMotion: reducesMotion).enumerated()), id: \.offset) { _, card in
                    flowCard(card: card, width: geometry.size.width)
                        .position(x: card.centerX * geometry.size.width, y: card.centerY * geometry.size.height)
                }
            }
            // 240: 大きな文字で見出しが高くなった時も、写真が流れて見える高さの下限の見当
            .frame(minHeight: 240)
            .accessibilityHidden(true)
            headline
        }
        .background { GeometryReader { geometry in fill(size: geometry.size) } }
        .foregroundStyle(RecapColor.ink.color)
        .accessibilityElement(children: .contain)
    }

    /// 地を下から満たす桃色の面。上の縁は recapWaitingFillTop で波打つ
    private func fill(size: CGSize) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: size.height * (1 + recapWaitingFillOverflow)))
            // 24: 波の縁がなめらかに見える区切りの数
            for step in 0...24 {
                let x = Double(step) / 24
                path.addLine(to: CGPoint(x: x * size.width, y: recapWaitingFillTop(progress: progress, x: x, elapsedSeconds: elapsedSeconds, reducesMotion: reducesMotion) * size.height))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height * (1 + recapWaitingFillOverflow)))
            path.closeSubpath()
        }
        .fill(RecapColor.pink.color)
        .accessibilityElement()
        // ja: ベストショットを選んでいます
        .accessibilityLabel(Text("Picking your best shots"))
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
        .accessibilityIdentifier("recap_evaluation_progress")
    }

    /// 流れる写真 1 枚。recapWaitingCardFill が決めた写真か色の四角を、白い縁の角の丸い四角に入れる
    private func flowCard(card: RecapWaitingFlowCard, width: CGFloat) -> some View {
        let side = card.side * width
        // 0.12: 写真が角の丸い四角に見え、写真の中身は削りすぎない丸み (モックの 12 選の写真の割合に近い値)
        let shape = RoundedRectangle(cornerRadius: side * 0.12)
        return Group {
            switch recapWaitingCardFill(sequence: card.sequence, imageCount: images.count) {
            case .image(let index):
                Image(decorative: images[index], scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(shape)
            case .color(let index):
                shape.fill(recapWaitingPalette[index].color)
            }
        }
        .frame(width: side, height: side)
        // 4: 写真どうしと地の色から写真を分けて見せる、モックの写真の白い縁の太さ
        .overlay(shape.strokeBorder(RecapColor.white.color, lineWidth: 4))
        .rotationEffect(.degrees(card.rotationDegrees))
    }

    /// 大きな見出し (finishedElapsedSeconds が nil の間は「読み込み中！お楽しみに！」、評価を最後まで終えた後は「できた！」) と、その下の入れ替わる文
    private var headline: some View {
        // 8: 見出しと文を 1 つのまとまりに見せる間隔の見当
        VStack(spacing: 8) {
            Group {
                if finishedElapsedSeconds == nil {
                    // ja: 読み込み中！
                    //
                    // お楽しみに！
                    Text("Loading!\nStay tuned!")
                } else {
                    // ja: できた！
                    Text("Done!")
                }
            }
            // 44: モックの大きな数字の次に大きく、2 行が幅 320 の画面にも収まる大きさ
            .font(RecapFont.zenKakuGothicNewBlack.font(size: 44, relativeTo: .largeTitle))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .scaleEffect(recapWaitingHeadlineScale(elapsedSeconds: elapsedSeconds, finishedElapsedSeconds: finishedElapsedSeconds, reducesMotion: reducesMotion))
            .accessibilityIdentifier("recap_waiting_headline")
            if finishedElapsedSeconds == nil {
                Text(recapWaitingMessages[recapWaitingMessageIndex(elapsedSeconds: elapsedSeconds, messageSeconds: messageSeconds, messageCount: recapWaitingMessages.count)])
                    // 16: 見出しより小さく、主役の見出しの補足に見える大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("recap_waiting_message")
            }
        }
        .padding(.horizontal, recapMockSideMargin)
        // 16: 見出しと、呼び出し側が下に置く「やめる」の間隔の見当
        .padding(.bottom, 16)
    }
}

/// 待つ間の画面がどの段にいるか
nonisolated enum RecapWaitingPhase: Equatable, Sendable {
    /// 評価している。「やめる」を出す
    case evaluating
    /// 評価を最後まで終え、振り返りを開く準備をしている。「できた！」の締めの動きを出す
    case finished
    /// 評価を最後まで終えずに (PCC を使えなかった時・保存してある評価を読めなかった時)、振り返りを開く準備をしている。「やめる」も「できた！」も出さない
    case opening
}

/// 評価を終えた後の待つ間の画面の段を、評価の終わり方 evaluationResult (保存してある評価を読めずに評価しなかった時は nil) と、「やめる」が押されたか isStopped から返す。
/// やめた時 (isStopped が true か、評価が取り消されて終わった時) は nil で、振り返りを開かずに最初の画面へ戻る。
/// 候補を渡し終え PCC を使えた時だけ finished (「できた！」の締めを見せてから開く)。それ以外は opening (締めを見せずに、理由のページや保存してある評価で開く)
nonisolated func recapWaitingPhaseAfterEvaluation(evaluationResult: RecapEvaluationResult?, isStopped: Bool) -> RecapWaitingPhase? {
    guard !isStopped, evaluationResult?.end != .cancelled else { return nil }
    return evaluationResult?.end == .finished && evaluationResult?.unavailableReason == nil ? .finished : .opening
}

/// AI が写真を選ぶのを待つ間の画面。待ち始めてからの秒数と、評価を最後まで終えてからの秒数を時計で数えて RecapWaitingContent に渡し、評価の間は下に「やめる」を出す。
/// 端末の「視差効果を減らす」の設定が入っている時は、写真を流さず真ん中の 1 枚を切り替え、満ちる面の縁を波打たせない (進み具合の面は出す)
struct RecapWaitingView: View {
    /// 評価の進み具合 (0〜1)
    let progress: Double
    /// 振り返りを作る流れが読んだ写真
    let images: [CGImage]
    /// 流れる写真の速さと、動きを控える時に写真を切り替える秒数 (RecapTuning.waitingFlipSeconds)
    let flipSeconds: Double
    /// 文を 1 つ出しておく秒数 (RecapTuning.waitingMessageSeconds)
    let messageSeconds: Double
    /// 今の段。評価の間だけ「やめる」を出し、評価を最後まで終えた時だけ「できた！」の締めの動きを出す
    let phase: RecapWaitingPhase
    /// 「やめる」を押した時の処理
    let onStop: () -> Void
    /// 待ち始めた時刻
    @State private var startDate = Date.now
    /// 評価を最後まで終えた時刻。終えていない時は nil
    @State private var finishedDate: Date?
    /// 端末の「視差効果を減らす」の設定
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// 時計に合わせて絵を描き直し、下に小さな「やめる」を置く。満ちる面は絵の下の外へはみ出して「やめる」の後ろまで塗る
    var body: some View {
        // 0: 満ちる面と「やめる」の間に地の色の隙間を作らないため (間隔は絵の側の余白で取る)
        VStack(spacing: 0) {
            TimelineView(.animation) { context in
                RecapWaitingContent(
                    elapsedSeconds: context.date.timeIntervalSince(startDate),
                    finishedElapsedSeconds: finishedDate.map { context.date.timeIntervalSince($0) },
                    flipSeconds: flipSeconds,
                    messageSeconds: messageSeconds,
                    progress: phase == .finished ? 1 : progress,
                    images: images,
                    reducesMotion: reducesMotion
                )
            }
            if phase == .evaluating {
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
                // 16: 画面の下の端から少し離す余白の見当
                .padding(.bottom, 16)
            }
        }
        .onChange(of: phase, initial: true) { _, phase in
            finishedDate = phase == .finished ? (finishedDate ?? .now) : nil
        }
    }
}
