import Foundation

/// 1 ページを見せる秒数の下限。開発者メニューでこれより短くできない。0 秒にすると、ページを数える割り算が成り立たず、開いた瞬間に最後のページへ飛ぶため
/// 0.5: 0 より大きく、既定の切り替わりの秒数 (0.6 秒) を少し下回る見当の値。ページが読めなくなるほど短くした時の動きを開発者メニューで確かめられる下限として選び、実測はしていない
nonisolated let minimumRecapPageDurationSeconds = 0.5

/// 振り返りのある時点で見せているページと、そのページが出てからの秒数
nonisolated struct RecapPlaybackPosition: Equatable, Sendable {
    /// 見せているページの番号 (0 から)
    var pageIndex: Int
    /// このページの前に見せていたページの番号。切り替わりの動きはこのページから始まる。振り返りを開いて最初のページの時は nil
    var fromPageIndex: Int?
    /// ページが出てからの秒数
    var elapsedSeconds: Double
}

/// 振り返りのページの進み方を、外から渡す時刻だけで決める時計。最後に操作した時点 (起点) のページと時刻を持ち、今の位置はその時点からの秒数で計算する。
/// 自分では時刻を読まないため、同じ時刻を渡せば同じ位置を返す
nonisolated struct RecapPlaybackClock: Equatable, Sendable {
    /// ページの数
    let pageCount: Int
    /// 起点のページの番号
    private(set) var anchorPageIndex = 0
    /// 起点のページの前に見せていたページの番号
    private(set) var anchorFromPageIndex: Int?
    /// 起点のページが出た時刻 (止めていた時間の分だけ後ろへずらす)
    private(set) var anchorDate: Date
    /// 止めた時刻。動いている時は nil
    private(set) var pausedDate: Date?

    /// pageCount ページの振り返りを、startDate に最初のページから見せ始める時計を作る。
    /// 起点のページと止めた時刻は操作でだけ変えるため private(set) にしていて、memberwise initializer がそれらを外から受け取れないため手で書く
    init(pageCount: Int, startDate: Date) {
        self.pageCount = pageCount
        self.anchorDate = startDate
    }

    /// 止めているか
    var isPaused: Bool {
        pausedDate != nil
    }

    /// now の時点で見せるページと、そのページが出てからの秒数を返す。pageDurationSeconds 秒たつごとに次のページへ進み、最後のページでは止まって秒数だけが増える。
    /// 止めている間は止めた時刻の位置を返す。pageDurationSeconds は minimumRecapPageDurationSeconds より短い時はその値にする
    func position(now: Date, pageDurationSeconds: Double) -> RecapPlaybackPosition {
        let pageDuration = max(pageDurationSeconds, minimumRecapPageDurationSeconds)
        let elapsedSeconds = max((pausedDate ?? now).timeIntervalSince(anchorDate), 0)
        let advancedPageCount = min(Int(elapsedSeconds / pageDuration), max(pageCount - 1 - anchorPageIndex, 0))
        guard advancedPageCount > 0 else {
            return RecapPlaybackPosition(pageIndex: anchorPageIndex, fromPageIndex: anchorFromPageIndex, elapsedSeconds: elapsedSeconds)
        }
        return RecapPlaybackPosition(
            pageIndex: anchorPageIndex + advancedPageCount,
            fromPageIndex: anchorPageIndex + advancedPageCount - 1,
            elapsedSeconds: elapsedSeconds - Double(advancedPageCount) * pageDuration
        )
    }

    /// now の時点で次のページへ進める。最後のページでは何もしない
    mutating func showNextPage(now: Date, pageDurationSeconds: Double) {
        let current = position(now: now, pageDurationSeconds: pageDurationSeconds)
        guard current.pageIndex < pageCount - 1 else { return }
        restart(pageIndex: current.pageIndex + 1, fromPageIndex: current.pageIndex, now: now)
    }

    /// now の時点で前のページへ戻す。最初のページでは最初のページを始めから見せ直す
    mutating func showPreviousPage(now: Date, pageDurationSeconds: Double) {
        let current = position(now: now, pageDurationSeconds: pageDurationSeconds)
        guard current.pageIndex > 0 else {
            restart(pageIndex: 0, fromPageIndex: nil, now: now)
            return
        }
        restart(pageIndex: current.pageIndex - 1, fromPageIndex: current.pageIndex, now: now)
    }

    /// now の時点で止める。止めている時は何もしない
    mutating func pause(now: Date) {
        guard pausedDate == nil else { return }
        pausedDate = now
    }

    /// now の時点で、止めた位置から動かし直す。止めていない時は何もしない
    mutating func resume(now: Date) {
        guard let pausedDate else { return }
        anchorDate += now.timeIntervalSince(pausedDate)
        self.pausedDate = nil
    }

    /// 起点を、now に pageIndex のページ (前のページは fromPageIndex) が出た時点にする。止めている時は止めたまま、その時点で止める
    private mutating func restart(pageIndex: Int, fromPageIndex: Int?, now: Date) {
        anchorPageIndex = pageIndex
        anchorFromPageIndex = fromPageIndex
        anchorDate = now
        if pausedDate != nil {
            pausedDate = now
        }
    }
}
