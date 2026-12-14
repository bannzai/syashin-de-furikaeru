// 画面の録画から、人のページだけが出ているコマを 0.5 秒ごとに PNG に書き、書いたコマごとに 1 行の JSON (PNG のファイル名と録画の先頭からの秒数) を標準出力に書く。
// 使い方: people-page-frames <録画のパス> <PNG を書くディレクトリ>
// 測る workflow が runner の中で使う (open-recap.py)。ほかのページには写真ライブラリの写真が出るため、次の 2 つを満たすコマだけを書く。
// - 画面の半分以上が、人のページの地の緑 (地が緑のページは人のページだけ)
// - 0.5 秒前と 0.5 秒後のコマも同じ (ページの変わり目を除くため)
// 冪等: 同じ録画から同じコマを同じ名前で書く。録画は読むだけで、どこへも送らない
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 書いた 1 コマ
struct PeoplePageFrame: Encodable {
    /// PNG のファイル名
    let image: String
    /// 録画の先頭からの秒数
    let seconds: Double
}

/// 人のページの地の緑 (RecapColor.green) の赤・緑・青 (0〜255)
let pageGreen = [0x3E, 0xE6, 0x51]

/// 赤・緑・青が color の画素を、人のページの地とみなすか。80: simulator の録画から読んだ地の緑 (赤 0・緑 233・青 48) との差の最大 62 に余裕を足した、1 つの色の差の上限 (ほかのページの地の色とは 100 以上違う)
func isPageGreen(color: [Int]) -> Bool {
    zip(color, pageGreen).allSatisfy { abs($0 - $1) <= 80 }
}

/// image が人のページの画面か。縮めた絵の画素の半分以上が地の緑の時に true
func isPeoplePage(image: CGImage) -> Bool {
    // 60 × 120: ページの色の割合だけを見るのに足りる粗さ
    let width = 60
    let height = 120
    guard
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fatalError("絵を縮める場所を作れない") }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = UnsafeRawBufferPointer(start: context.data, count: width * height * 4)
    return stride(from: 0, to: pixels.count, by: 4).filter { isPageGreen(color: [Int(pixels[$0]), Int(pixels[$0 + 1]), Int(pixels[$0 + 2])]) }.count * 2
        >= width * height
}

/// 録画 video の先頭から seconds 秒のコマ。読めない時はエラーを投げる
func frame(video: AVURLAsset, seconds: Double) async throws -> CGImage {
    let generator = AVAssetImageGenerator(asset: video)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    return try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
}

/// image を PNG として url に書く。書けない時は落ちる
func writePNG(image: CGImage, url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError("PNG を書けない: \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("PNG を書けない: \(url.path)") }
}

/// 録画のパス videoPath から人のページのコマを選び、outputPath のディレクトリに書いて、書いたコマを標準出力に書く
func writePeoplePageFrames(videoPath: String, outputPath: String) async throws {
    let video = AVURLAsset(url: URL(filePath: videoPath))
    // 0.5: 人のページは 5.6 秒出ているため、途中で丸が増える様子も残る間隔
    let times = Array(stride(from: 0, to: try await video.load(.duration).seconds, by: 0.5))
    var isPeoplePages: [Bool] = []
    for seconds in times {
        // false: 録画の終わりの、読めないコマは残さないため
        isPeoplePages.append((try? await frame(video: video, seconds: seconds)).map(isPeoplePage(image:)) ?? false)
    }
    var writtenCount = 0
    for index in times.indices.dropFirst().dropLast() where isPeoplePages[(index - 1)...(index + 1)].allSatisfy({ $0 }) {
        writtenCount += 1
        let name = "people-page-turn-\(writtenCount).png"
        writePNG(image: try await frame(video: video, seconds: times[index]), url: URL(filePath: outputPath).appending(path: name))
        print(String(decoding: try JSONEncoder().encode(PeoplePageFrame(image: name, seconds: times[index])), as: UTF8.self))
    }
}

try await writePeoplePageFrames(videoPath: CommandLine.arguments[1], outputPath: CommandLine.arguments[2])
