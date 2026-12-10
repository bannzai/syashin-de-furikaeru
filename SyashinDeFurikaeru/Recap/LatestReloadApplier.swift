import Foundation

/// 重なった読み直しのうち、最後に始めた読み直しの結果だけを反映する入れ物。
/// 振り返りの画面が 1 つ持ち、開いている振り返りを保存先から読み直す時に reload を呼ぶ (遅れて終わった古い読み直しが、新しい 12 選を古い 12 選で上書きしないため)
@MainActor
final class LatestReloadApplier {
    /// 始めた読み直しの数
    private var startedReloadCount = 0

    /// load で読み、読んでいる間に次の reload が始まっていなければ、読んだ値を apply に渡す。次の reload が始まっていた時は読んだ値を捨てる
    func reload<Value>(load: () async -> Value, apply: (Value) -> Void) async {
        startedReloadCount += 1
        // 読む前の番号を覚える (読んでいる間に次の reload が startedReloadCount を進めるため、読んだ後の値と比べる)
        let reloadNumber = startedReloadCount
        let value = await load()
        guard reloadNumber == startedReloadCount else { return }
        apply(value)
    }
}
