import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// 振り返りの画像を書き出せなかった理由
nonisolated enum RecapPageImageError: Error, Equatable {
    /// ページを画像に描けなかった
    case renderFailed
    /// 描いた画像を PNG にできなかった
    case encodeFailed
}

/// page の動きが全部終わった時の絵を、tuning の書き出す画像の大きさ (ピクセル) の画像にして返す。描けない時は nil
@MainActor func renderRecapPageImage(page: any RecapPage, tuning: RecapTuning) -> CGImage? {
    let renderer = ImageRenderer(
        content: RecapFrameView(
            pages: [page],
            position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning)),
            tuning: tuning,
            // 1 ピクセル未満の大きさでは描けないため、開発者メニューで 0 以下にした時も 1 ピクセルにする
            size: CGSize(width: max(tuning.exportPixelWidth, 1), height: max(tuning.exportPixelHeight, 1))
        )
    )
    // 1: 書き出す大きさをピクセルで指定するため、1 ポイントを 1 ピクセルで描く
    renderer.scale = 1
    return renderer.cgImage
}

/// page の動きが全部終わった時の絵を PNG にして directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする
@MainActor func writeRecapPageImage(page: any RecapPage, tuning: RecapTuning, directory: URL, fileName: String) throws -> URL {
    guard let image = renderRecapPageImage(page: page, tuning: tuning) else {
        throw RecapPageImageError.renderFailed
    }
    let fileURL = directory.appending(path: fileName)
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
        throw RecapPageImageError.encodeFailed
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw RecapPageImageError.encodeFailed
    }
    try (data as Data).write(to: fileURL, options: .atomic)
    return fileURL
}
