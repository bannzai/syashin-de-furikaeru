// 画面の絵にある文字を Vision で読み、絵ごとに 1 行の JSON (絵のファイル名と、上から順の文字) を標準出力に書く。
// 使い方: read-screen-texts <絵のパス>...
// 測る workflow が runner の中で、撮った画面のうち人のページだけを見分けるために使う (open-recap.py)。絵は読むだけで、書き換えず、どこへも送らない
import Foundation
import Vision

/// 1 枚の絵から読んだ文字
struct ScreenTexts: Encodable {
    /// 絵のファイル名
    let image: String
    /// 読んだ文字を、絵の上から順に並べたもの
    let texts: [String]
}

for path in CommandLine.arguments.dropFirst() {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // en-US: アプリを英語で起動して撮るため
    request.recognitionLanguages = ["en-US"]
    let url = URL(filePath: path)
    try VNImageRequestHandler(url: url).perform([request])
    print(
        String(
            decoding: try JSONEncoder().encode(
                ScreenTexts(
                    image: url.lastPathComponent,
                    texts: (request.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap { $0.topCandidates(1).first?.string })),
            as: UTF8.self))
}
