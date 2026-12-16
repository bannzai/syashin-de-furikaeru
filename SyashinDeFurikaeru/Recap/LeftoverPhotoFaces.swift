import Foundation

/// 前の版 (一緒に写った人のページがあった版。TestFlight の 1.0.0 (17)・(18)) が、写真ごとの顔を調べた結果を保存したディレクトリの名前。Application Support の下にあった
nonisolated let leftoverPhotoFacesDirectoryName = "PhotoFaces"

/// applicationSupportDirectory の下に前の版が保存した顔の情報のディレクトリ (leftoverPhotoFacesDirectoryName) があれば、中のファイルごと消す。
/// 無い時は何もしない (何度呼んでも同じ結果になる)。消せなかった時は、次にアプリを開いた時にもう一度消す (この版は顔の情報を使わず、利用者に見せる失敗が無いため投げない)
nonisolated func removeLeftoverPhotoFaces(applicationSupportDirectory: URL) {
    try? FileManager.default.removeItem(at: applicationSupportDirectory.appending(path: leftoverPhotoFacesDirectoryName, directoryHint: .isDirectory))
}
