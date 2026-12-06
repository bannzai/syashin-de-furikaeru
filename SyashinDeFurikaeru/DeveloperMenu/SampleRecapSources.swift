import CoreGraphics
import Foundation
import Synchronization

/// 開発者メニューの見本の評価で、1 枚の評価を返すまで待つ秒数。
/// 0.5: 見本の候補 (60 枚) を評価し終えるまで 30 秒ほどかかり、リモートの simulator の操作でも評価の途中で「やめる」を押せる長さ
nonisolated let sampleRecapEvaluationSeconds = 0.5

/// 開発者メニューの見本の 1 年のひとこと
nonisolated let sampleRecapYearComment = "寄り道と夜更かしで出来た 1 年。予定どおりの写真は 1 枚もないのに全部ちゃんと楽しそう。"

/// 開発者メニューで振り返りを見本で開く時の RecapSources。写真ライブラリは SampleRecapPhotoLibrary、写真は単色の見本の画像、
/// PCC の代わりに決まった評価と 1 年のひとことを返し、評価は sampleRecapStore(generation:) に保存する (本物の評価と混ぜないため)。
/// unavailableReason を渡すと、PCC をその理由で使えないものとして扱う (使えるかの判定がその理由を返し、1 年のひとことを頼むと失敗する)
nonisolated func sampleRecapSources(unavailableReason: RecapUnavailableReason?, generation: Int) -> RecapSources {
    let counter = SampleEvaluationCounter()
    return RecapSources(
        library: SampleRecapPhotoLibrary(),
        store: sampleRecapStore(generation: generation),
        requestPhotoAccess: {},
        loadImage: { try sampleImage(sampleIdentifier: $0, longEdgePixels: $1) },
        generate: { _, _ in
            try await Task.sleep(for: .seconds(sampleRecapEvaluationSeconds))
            return sampleRecapEvaluationContent(order: counter.next())
        },
        generateYearComment: { _, _ in
            try await Task.sleep(for: .seconds(sampleRecapEvaluationSeconds))
            // 上限・通信できない時の本物の PCC と同じく、頼むと失敗させる (保存した評価で開いた時に、ひとこと無しで出ることを見本で確かめるため)
            if let unavailableReason {
                throw SampleRecapUnavailableError(reason: unavailableReason)
            }
            return sampleRecapYearComment
        },
        unavailableReason: { unavailableReason }
    )
}

/// 開発者メニューの見本の評価を置く、端末の一時ディレクトリの SampleYearEvaluations
nonisolated let sampleRecapStoresDirectory = URL.temporaryDirectory.appending(path: "SampleYearEvaluations", directoryHint: .isDirectory)

/// 開発者メニューの見本の評価の保存先。sampleRecapStoresDirectory の下の generation の番号のディレクトリ。
/// 「見本の評価を消す」のたびに番号を変える (消す前に始めた評価がまだ書き込んでいても、消した後の見本に混ざらないようにするため)
nonisolated func sampleRecapStore(generation: Int) -> YearEvaluationsStore {
    YearEvaluationsStore(directory: sampleRecapStoresDirectory.appending(path: String(generation), directoryHint: .isDirectory))
}

/// 「見本の評価を消す」: generation より前の番号も含めて見本の評価をすべて消し、次に使う番号 (generation + 1) を返す。
/// 消した後に前の番号の保存先へ書き込まれても、返した番号の保存先には混ざらない。消すディレクトリが無い時も同じ番号を返す
nonisolated func resetSampleRecapStores(generation: Int) -> Int {
    try? FileManager.default.removeItem(at: sampleRecapStoresDirectory)
    return generation + 1
}

/// 見本の評価の order 番目 (0 から) に返す評価の中身。点数を 50〜99 に散らし (順位が見分けられるようにするため)、賞の名前に番号を付ける
nonisolated func sampleRecapEvaluationContent(order: Int) -> PhotoEvaluationContent {
    PhotoEvaluationContent(
        // 37: 50 と互いに素で、続けて評価した写真の点数が離れる歩幅。50 + 0〜49 で 50〜99 の点数にする
        score: 50 + order * 37 % 50,
        awardTitle: "見本の賞 \(order + 1)",
        comment: samplePhotoEvaluationContent.comment
    )
}

/// 見本の評価を返した回数。評価は別々のタスクから呼ばれるため Mutex で守る
private nonisolated final class SampleEvaluationCounter: Sendable {
    /// 返した回数
    private let count = Mutex(0)

    /// 今の回数を返し、1 増やす
    func next() -> Int {
        count.withLock { value in
            defer { value += 1 }
            return value
        }
    }
}

/// 開発者メニューの見本で、PCC を使えない理由を選んだ時に 1 年のひとことの依頼が投げるエラー
nonisolated struct SampleRecapUnavailableError: Error {
    /// 選んだ使えない理由
    let reason: RecapUnavailableReason
}
