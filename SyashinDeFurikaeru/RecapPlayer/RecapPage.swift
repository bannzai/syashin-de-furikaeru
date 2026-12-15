import CoreGraphics
import SwiftUI

/// 振り返りの 1 ページ。振り返りの入れ物 (RecapPlayerView) はこの形のページの並びを受け取って順に見せるため、ページを足す時に入れ物を変えなくてよい。
/// ページの絵は、ページが出てからの秒数 (elapsedSeconds) と調整する値だけで決まる。同じ秒数を渡せば同じ絵になる (動画のコマとしても書き出すため)
nonisolated protocol RecapPage: Sendable {
    /// ページの背景色。切り替わりの間は前のページの背景色から変わっていく
    var backgroundColor: RecapColor { get }
    /// ページの文字の色。入れ物が描く進み具合の線の、まだ見ていない部分の色にも使う
    var foregroundColor: RecapColor { get }
    /// 入れ物が描く進み具合の線の見た部分と、ページの名前の行 (アプリの名前・ページの番号と名前・閉じるボタン) の色
    var chromeColor: RecapColor { get }
    /// 進み具合の線の、まだ見ていない部分の濃さ (0〜1)
    var progressTrackOpacity: Double { get }
    /// ページの名前の行の右に出す、このページの名前。番号は入れ物が並びの順で付ける
    var pageName: LocalizedStringResource { get }
    /// ページが出てから elapsedSeconds 秒たった時の、ページの切り替わりで前後のページとの間を動く要素。同じ id の要素が前のページにあれば、その位置と大きさから動いてくる
    func heroElements(elapsedSeconds: Double, tuning: RecapTuning) -> [RecapHeroElement]
    /// ページが出てから elapsedSeconds 秒たった時の、動く要素の上に重ねるこのページだけの要素。size は画面 (書き出す時は画像) の大きさ
    @MainActor func content(size: CGSize, elapsedSeconds: Double, tuning: RecapTuning) -> AnyView
    /// このページを出している間に、入れ物がページの下に左から並べるボタンの操作 (場所と人を入れるかの切り替えだけは、形の名前の行の右に置く)。ボタンを出さないページは空
    var actions: [RecapPageAction] { get }
    /// 動きが終わる秒数 (recapMotionFinishedSeconds) の後は、次のページに替わるまで同じ絵のままか。動画の書き出しは、同じ絵のままのページのコマを描き直さない
    var isStillAfterMotion: Bool { get }
}

nonisolated extension RecapPage {
    /// 文字と同じ色
    var chromeColor: RecapColor {
        foregroundColor
    }

    /// モックの進み具合の線の値: 黒い文字のページは黒の 20%、白い文字のページは白の 25%
    var progressTrackOpacity: Double {
        foregroundColor == .ink ? 0.2 : 0.25
    }

    /// ボタンを出さない
    var actions: [RecapPageAction] {
        []
    }

    /// 同じ絵のまま
    var isStillAfterMotion: Bool {
        true
    }
}

/// 入れ物がページの下に出すボタンの操作。ボタンはページの絵に入れず、入れ物が重ねる
nonisolated enum RecapPageAction: Hashable, Sendable {
    /// 1 年のハイライト (12 選) の 1 枚を、その写真の月の評価済みの別の写真に入れ替える
    case swapYearHighlight
    /// 最後のページで選んだ形 (RecapShareLayout) のまとめの画像を共有する
    case shareSummaryImage
    /// 最後のページより前のページが移り変わる動画を共有する
    case shareVideo
    /// 最後のページで、共有する動画とまとめの画像に、行った場所と一緒に写った人を入れるかを切り替える
    case toggleSharedPlacesAndPeople
}

/// 振り返りで使う色 (sRGB の赤・緑・青をそれぞれ 0〜1 で表す)。切り替わりの途中の色を計算するために、SwiftUI の Color ではなく成分で持つ
nonisolated struct RecapColor: Equatable, Sendable {
    /// 赤 (0〜1)
    var red: Double
    /// 緑 (0〜1)
    var green: Double
    /// 青 (0〜1)
    var blue: Double

    /// 画面に描く色
    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }
}

/// ページの切り替わりで前後のページの間を動く要素 (数字・角の丸い四角)
nonisolated struct RecapHeroElement: Equatable, Sendable {
    /// 何を描く要素か
    nonisolated enum Kind: Equatable, Sendable {
        /// 角の丸い四角。cornerRadius は画面の幅を 1 とした角の丸みの半径
        case roundedRectangle(cornerRadius: Double)
        /// 数字。frame の高さいっぱいの大きさの文字で、1 行で描く。frame の幅に収まらない時は、数え上がりの最後に見せる finalValue が収まる大きさまで小さくする。
        /// isCentered が true なら frame の中央に、false なら左端に寄せる
        case number(value: Int, finalValue: Int, isCentered: Bool)
    }

    /// 前後のページで同じ要素を見つけるための名前
    var id: String
    /// 何を描く要素か
    var kind: Kind
    /// 位置と大きさ。画面の幅と高さをそれぞれ 1 とした割合
    var frame: CGRect
    /// 色
    var color: RecapColor
    /// frame の中心を軸に時計回りに傾ける角度 (度)。角の丸い四角 (roundedRectangle) にだけ効く。0 (傾けない) を既定にするのは、傾けるのはモックで傾いている角の丸い四角だけのため
    var rotationDegrees: Double = 0
}

/// ページの切り替わりの途中の要素。opacity は濃さ (0〜1。前のページにだけある要素は消えていき、次のページにだけある要素は現れてくる)
nonisolated struct RecapVisibleHeroElement: Equatable, Sendable {
    /// 描く要素
    var element: RecapHeroElement
    /// 濃さ (0〜1)
    var opacity: Double
}

/// 振り返りのある時点の絵のうち、ページの切り替わりで変わる部分
nonisolated struct RecapFrameAppearance: Equatable, Sendable {
    /// 背景色
    var backgroundColor: RecapColor
    /// 動く要素 (前のページの並び、次のページにだけある要素の順)
    var heroElements: [RecapVisibleHeroElement]
    /// 今のページだけの要素の濃さ (0〜1)
    var contentOpacity: Double
    /// 前のページだけの要素の濃さ (0〜1)。前のページが無い時は 0
    var previousContentOpacity: Double
}

/// ページが出てから elapsedSeconds 秒たった時の、切り替わりの進み具合 (0〜1。始めはゆっくり、途中で速く、終わりはゆっくり)。
/// transitionSeconds が 0 以下の時は切り替わりの動きを見せず 1 を返す
nonisolated func recapTransitionProgress(elapsedSeconds: Double, transitionSeconds: Double) -> Double {
    guard transitionSeconds > 0 else { return 1 }
    let linear = min(max(elapsedSeconds / transitionSeconds, 0), 1)
    return linear < 0.5 ? 4 * linear * linear * linear : 1 - pow(-2 * linear + 2, 3) / 2
}

/// ページが出てから elapsedSeconds 秒たった時の、数え上がりの進み具合 (0〜1。始めは速く、終わりはゆっくり)。棒が伸びる長さにも使う。
/// countUpSeconds が 0 以下の時は数え上がりを見せず 1 を返す
nonisolated func recapCountUpProgress(elapsedSeconds: Double, countUpSeconds: Double) -> Double {
    guard countUpSeconds > 0 else { return 1 }
    return 1 - pow(1 - min(max(elapsedSeconds / countUpSeconds, 0), 1), 3)
}

/// ページが出てから elapsedSeconds 秒たった時に、0 から target まで数え上がる数字が見せる値。0 秒で 0、countUpSeconds 秒以降は target
nonisolated func recapCountedUpValue(target: Int, elapsedSeconds: Double, countUpSeconds: Double) -> Int {
    Int((Double(target) * recapCountUpProgress(elapsedSeconds: elapsedSeconds, countUpSeconds: countUpSeconds)).rounded(.down))
}

/// ページの動き (数え上がりと切り替わり) が全部終わった時の、ページが出てからの秒数。画像に書き出す時に、この秒数の絵を使う
nonisolated func recapMotionFinishedSeconds(tuning: RecapTuning) -> Double {
    max(tuning.countUpSeconds, tuning.pageTransitionSeconds, 0)
}

/// pages の position の時点の、背景色・動く要素・ページだけの要素の濃さを返す。
/// position.fromPageIndex のページ (前のページ) は動きが終わった時の絵から、position.pageIndex のページへ、tuning.pageTransitionSeconds 秒かけて変わる
nonisolated func recapFrameAppearance(pages: [any RecapPage], position: RecapPlaybackPosition, tuning: RecapTuning) -> RecapFrameAppearance {
    let page = pages[position.pageIndex]
    let pageElements = page.heroElements(elapsedSeconds: position.elapsedSeconds, tuning: tuning)
    guard let fromPageIndex = position.fromPageIndex, pages.indices.contains(fromPageIndex) else {
        return RecapFrameAppearance(
            backgroundColor: page.backgroundColor,
            heroElements: pageElements.map { RecapVisibleHeroElement(element: $0, opacity: 1) },
            contentOpacity: 1,
            previousContentOpacity: 0
        )
    }
    let fromPage = pages[fromPageIndex]
    let progress = recapTransitionProgress(elapsedSeconds: position.elapsedSeconds, transitionSeconds: tuning.pageTransitionSeconds)
    let fromElements = fromPage.heroElements(elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning), tuning: tuning)
    return RecapFrameAppearance(
        backgroundColor: interpolated(from: fromPage.backgroundColor, to: page.backgroundColor, progress: progress),
        heroElements: fromElements.map { fromElement in
            guard let toElement = pageElements.first(where: { $0.id == fromElement.id }) else {
                return RecapVisibleHeroElement(element: fromElement, opacity: 1 - progress)
            }
            return RecapVisibleHeroElement(element: interpolated(from: fromElement, to: toElement, progress: progress), opacity: 1)
        } + pageElements.filter { element in !fromElements.contains { $0.id == element.id } }.map { RecapVisibleHeroElement(element: $0, opacity: progress) },
        contentOpacity: progress,
        previousContentOpacity: 1 - progress
    )
}

/// from から to へ progress (0〜1) だけ進んだ値
nonisolated func interpolated(from: Double, to: Double, progress: Double) -> Double {
    from + (to - from) * progress
}

/// from から to へ progress (0〜1) だけ進んだ色
nonisolated func interpolated(from: RecapColor, to: RecapColor, progress: Double) -> RecapColor {
    RecapColor(
        red: interpolated(from: from.red, to: to.red, progress: progress),
        green: interpolated(from: from.green, to: to.green, progress: progress),
        blue: interpolated(from: from.blue, to: to.blue, progress: progress)
    )
}

/// from から to へ progress (0〜1) だけ進んだ位置と大きさ
nonisolated func interpolated(from: CGRect, to: CGRect, progress: Double) -> CGRect {
    CGRect(
        x: interpolated(from: from.minX, to: to.minX, progress: progress),
        y: interpolated(from: from.minY, to: to.minY, progress: progress),
        width: interpolated(from: from.width, to: to.width, progress: progress),
        height: interpolated(from: from.height, to: to.height, progress: progress)
    )
}

/// 同じ id の 2 つの要素の、from から to へ progress (0〜1) だけ進んだ要素。数字は to の値を見せ、角の丸みは種類が同じ時だけ途中の値にする。傾きは途中の角度にする
nonisolated func interpolated(from: RecapHeroElement, to: RecapHeroElement, progress: Double) -> RecapHeroElement {
    var kind = to.kind
    if case .roundedRectangle(let fromCornerRadius) = from.kind, case .roundedRectangle(let toCornerRadius) = to.kind {
        kind = .roundedRectangle(cornerRadius: interpolated(from: fromCornerRadius, to: toCornerRadius, progress: progress))
    }
    return RecapHeroElement(
        id: to.id,
        kind: kind,
        frame: interpolated(from: from.frame, to: to.frame, progress: progress),
        color: interpolated(from: from.color, to: to.color, progress: progress),
        rotationDegrees: interpolated(from: from.rotationDegrees, to: to.rotationDegrees, progress: progress)
    )
}
