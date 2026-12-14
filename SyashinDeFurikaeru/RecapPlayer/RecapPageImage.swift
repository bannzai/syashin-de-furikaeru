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
    // 1 ピクセル未満の大きさでは描けないため、開発者メニューで 0 以下にした時も 1 ピクセルにする
    let pixelWidth = max(tuning.exportPixelWidth, 1)
    let pixelHeight = max(tuning.exportPixelHeight, 1)
    return renderRecapImage(
        content: RecapFrameView(
            pages: [page],
            position: RecapPlaybackPosition(pageIndex: 0, fromPageIndex: nil, elapsedSeconds: recapMotionFinishedSeconds(tuning: tuning)),
            tuning: tuning,
            size: CGSize(width: pixelWidth, height: pixelHeight)
        ),
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight
    )
}

/// content を、横 pixelWidth・縦 pixelHeight (どちらも 1 以上のピクセル) の画像に 1 ポイントを 1 ピクセルで描いて返す。描けない時は nil
@MainActor func renderRecapImage(content: some View, pixelWidth: Int, pixelHeight: Int) -> CGImage? {
    guard
        let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { return nil }
    drawRecapContent(content: content, context: context)
    return context.makeImage()
}

/// content を context に、1 ポイントを 1 ピクセルで描く
@MainActor func drawRecapContent(content: some View, context: CGContext) {
    // ImageRenderer.cgImage は使わず、用意した CGContext に描く。cgImage は描き終わるのを待つ時間に上限があり、超えると黒い画像を返す
    // (GitHub Actions の runner で「image provider ... timed out while waiting for phase 6」の行の後に黒い画像が返った。issue #35)
    // 1: 書き出す大きさをピクセルで指定するため、1 ポイントを 1 ピクセルで描く
    ImageRenderer(content: content).render(rasterizationScale: 1) { _, draw in
        draw(context)
    }
}

/// 共有シートに渡すファイル (まとめの画像と振り返りの動画) の名前の頭。起動した時に残りを消すために、ほかのファイルと見分ける
nonisolated let sharedRecapFilePrefix = "photo-recap-"

/// directory に残った、共有シートに渡したまとめの画像と振り返りの動画 (書きかけの動画を含む) を消す。共有シートを開いたまま・動画を書いている途中でアプリが終わると、消す処理が動かずに残るため、起動した時に消す。
/// 共有に渡したファイルは共有シートを閉じたら消す決まり (.claude/rules/keep-photo-data-within-apple.md)。消せないファイルは次の起動で消し直す
nonisolated func removeLeftoverSharedRecapFiles(directory: URL) {
    for fileURL in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] where fileURL.lastPathComponent.hasPrefix(sharedRecapFilePrefix) && ["png", "mp4"].contains(fileURL.pathExtension) {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// page の動きが全部終わった時の絵を PNG にして directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする
@MainActor func writeRecapPageImage(page: any RecapPage, tuning: RecapTuning, directory: URL, fileName: String) throws -> URL {
    guard let image = renderRecapPageImage(page: page, tuning: tuning) else {
        throw RecapPageImageError.renderFailed
    }
    return try writeRecapPNG(image: image, directory: directory, fileName: fileName)
}

/// image を PNG にして directory の fileName に書き、そのファイルの URL を返す。同じ名前のファイルがあれば上書きする
nonisolated func writeRecapPNG(image: CGImage, directory: URL, fileName: String) throws -> URL {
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
