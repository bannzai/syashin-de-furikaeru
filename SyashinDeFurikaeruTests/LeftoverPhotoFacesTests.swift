import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 前の版が保存した顔の情報を消す処理 (removeLeftoverPhotoFaces) のテスト。テストごとに一時フォルダの下に、Application Support の代わりのフォルダを作る
struct LeftoverPhotoFacesTests {
    /// Application Support の代わりのフォルダ。テストごとに別の名前にし、ほかのテストと混ざらないようにする
    private let applicationSupportDirectory = FileManager.default.temporaryDirectory.appending(path: "LeftoverPhotoFacesTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// 前の版が保存した顔の情報のフォルダ (中にファイルがある) を消し、同じ場所のほかのファイル (評価の保存先) は消さない
    @Test func removesSavedPhotoFacesOnly() throws {
        let photoFacesDirectory = applicationSupportDirectory.appending(path: "PhotoFaces", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photoFacesDirectory, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: photoFacesDirectory.appending(path: "faces.plist"))
        let otherFile = applicationSupportDirectory.appending(path: "YearEvaluations.json")
        try Data("{}".utf8).write(to: otherFile)
        defer { try? FileManager.default.removeItem(at: applicationSupportDirectory) }

        removeLeftoverPhotoFaces(applicationSupportDirectory: applicationSupportDirectory)

        #expect(!FileManager.default.fileExists(atPath: photoFacesDirectory.path()))
        #expect(FileManager.default.fileExists(atPath: otherFile.path()))
    }

    /// 保存が無い時 (顔を保存しなかった版から上げた時・Application Support がまだ無い時) は、何も作らず失敗もしない
    @Test func doesNothingWithoutSavedPhotoFaces() {
        removeLeftoverPhotoFaces(applicationSupportDirectory: applicationSupportDirectory)

        #expect(!FileManager.default.fileExists(atPath: applicationSupportDirectory.path()))
    }

    /// 2 回続けて開いた時も、2 回目は消すものが無いまま失敗せず、顔の情報のフォルダは無いまま
    @Test func removingTwiceLeavesNoPhotoFaces() throws {
        let photoFacesDirectory = applicationSupportDirectory.appending(path: "PhotoFaces", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photoFacesDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: applicationSupportDirectory) }

        removeLeftoverPhotoFaces(applicationSupportDirectory: applicationSupportDirectory)
        removeLeftoverPhotoFaces(applicationSupportDirectory: applicationSupportDirectory)

        #expect(!FileManager.default.fileExists(atPath: photoFacesDirectory.path()))
        #expect(FileManager.default.fileExists(atPath: applicationSupportDirectory.path()))
    }
}
