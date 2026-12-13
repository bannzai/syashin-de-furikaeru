// 顔の計測の写真の組 (scripts/face-measurement/download-dataset.py が取得した写真) を、iOS Simulator の写真ライブラリへ入れる前に、
// 撮った日時を今年の 1 月 1 日から今日の前日までに散らした写しにする。
// アプリは今年撮った写真だけを調べるため、Wikimedia Commons の写真の撮った日時 (過去の年) のままでは人のページに出ない。
// 写真の並びはファイル名の MD5 の順に混ぜてから日時を割り当てる (写真の組のファイル名は人ごとに並んでおり、そのままでは同じ人の写真が同じ時期に固まるため)。
//
// 使い方: swift set-photo-dates.swift <写真の組のディレクトリ> <写しを置くディレクトリ>
// 冪等: 同じ写真の組からは、実行した日が同じなら同じ日時の写しを作り直す。写真は <写しを置くディレクトリ> の外へ出さない (リポジトリ・PR・artifact に入れない)
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// sourceDirectory の JPEG の写真を、撮った日時を今年の 1 月 1 日から今日の前日までに等しい間隔で散らした写しにして outputDirectory に書き、書けなかった写真の枚数を返す
func writePhotosWithThisYearDates(sourceDirectory: URL, outputDirectory: URL) throws -> Int {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    let calendar = Calendar(identifier: .gregorian)
    let yearStart = calendar.date(from: DateComponents(year: calendar.component(.year, from: .now), month: 1, day: 1))!
    // 今日の 0 時まで: 今日の日付の写真を作らず、撮った日時が今より後にならないようにする
    let rangeSeconds = calendar.startOfDay(for: .now).timeIntervalSince(yearStart)
    // MD5 は混ぜる順を決めるためだけに使い、安全のためには使わない
    let names = try FileManager.default.contentsOfDirectory(atPath: sourceDirectory.path).filter { $0.hasSuffix(".jpg") }
        .sorted { Insecure.MD5.hash(data: Data($0.utf8)).description < Insecure.MD5.hash(data: Data($1.utf8)).description }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    // EXIF の日時の書式 (Exif 2.3 の DateTimeOriginal)
    formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
    var failures = 0
    for (index, name) in names.enumerated() {
        guard let source = CGImageSourceCreateWithURL(sourceDirectory.appendingPathComponent(name) as CFURL, nil),
            let destination = CGImageDestinationCreateWithURL(outputDirectory.appendingPathComponent(name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else {
            failures += 1
            continue
        }
        // 写真を等しい間隔で並べ、間の真ん中の時刻にする (1 月 1 日の 0 時ちょうどと最後の日の 24 時を避ける)
        let dateText = formatter.string(from: yearStart.addingTimeInterval(rangeSeconds * (Double(index) + 0.5) / Double(names.count)))
        CGImageDestinationAddImageFromSource(
            destination, source, 0,
            [
                kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: dateText, kCGImagePropertyExifDateTimeDigitized: dateText],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: dateText],
            ] as CFDictionary)
        if !CGImageDestinationFinalize(destination) {
            failures += 1
        }
    }
    print("写真 \(names.count - failures) 枚の日時を \(formatter.string(from: yearStart)) から今日の前日までに散らした (失敗 \(failures) 枚)")
    return failures
}

guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write(Data("使い方: swift set-photo-dates.swift <写真の組のディレクトリ> <写しを置くディレクトリ>\n".utf8))
    exit(2)
}
exit(
    try writePhotosWithThisYearDates(sourceDirectory: URL(fileURLWithPath: CommandLine.arguments[1]), outputDirectory: URL(fileURLWithPath: CommandLine.arguments[2])) == 0
        ? 0 : 1)
