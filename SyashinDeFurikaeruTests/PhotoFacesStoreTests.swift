import CoreGraphics
import CryptoKit
import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 写真ごとの顔を調べた結果を端末に保存する置き場 (PhotoFacesStore) のテスト。
/// 顔は数値と枠だけで作る (実在の人の写真をリポジトリに入れないため)。ファイルはテストごとの一時ディレクトリに置く
struct PhotoFacesStoreTests {
    /// テストごとに分けた一時ディレクトリの中の、保存するファイルの場所
    private let fileURL = FileManager.default.temporaryDirectory.appending(path: "PhotoFacesStoreTests-\(UUID().uuidString)/PhotoFaces/faces.plist", directoryHint: .notDirectory)

    /// 識別子 identifier の写真。最後に変えた日時は 2026 年 1 月 1 日 0 時 (UTC) から modifiedSeconds 秒後で、nil の時は写真ライブラリが日時を持っていない写真
    private nonisolated func photo(identifier: String, modifiedSeconds: Double? = 0) -> LibraryPhoto {
        LibraryPhoto(
            localIdentifier: identifier,
            // 1_767_225_600: 2026-01-01T00:00:00Z の UNIX 時刻
            creationDate: Date(timeIntervalSince1970: 1_767_225_600),
            isFavorite: false,
            isScreenshot: false,
            modificationDate: modifiedSeconds.map { Date(timeIntervalSince1970: 1_767_225_600 + $0) }
        )
    }

    /// 写真 assetLocalIdentifier の顔 1 つ (数値は x 軸の向き、枠は左上の一辺 0.2 の正方形)
    private nonisolated func face(assetLocalIdentifier: String) -> DetectedFace {
        DetectedFace(assetLocalIdentifier: assetLocalIdentifier, feature: [1, 0], boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.2), sidePixels: 204.8)
    }

    /// store から、写真 "a" に顔 1 つ・写真 "b" に顔が無い結果を調べて覚えさせ、保存する
    private func saveFacesOfAAndB(store: PhotoFacesStore, photos: [LibraryPhoto]) async throws {
        await store.prepare(photos: photos, version: currentPhotoFacesVersion)
        _ = try await store.faces(assetLocalIdentifier: "a") { [self] in [face(assetLocalIdentifier: $0)] }
        _ = try await store.faces(assetLocalIdentifier: "b") { _ in [] }
        try await store.save()
    }

    /// 保存した結果は、次に開いた時 (同じファイルの新しい置き場) に、顔の無い写真の結果も含めて読み直さずに返す
    @Test func savedFacesAreReusedAfterRelaunch() async throws {
        let photos = [photo(identifier: "a"), photo(identifier: "b")]
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: photos)
        let relaunched = PhotoFacesStore(fileURL: fileURL)
        await relaunched.prepare(photos: photos, version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        let load: @Sendable (String) async throws -> [DetectedFace] = {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(try await relaunched.faces(assetLocalIdentifier: "a", load: load) == [face(assetLocalIdentifier: "a")])
        #expect(try await relaunched.faces(assetLocalIdentifier: "b", load: load) == [])
        #expect(recorder.recorded.isEmpty)
    }

    /// 消えた写真と、最後に変えた日時が変わった写真の結果は捨てて調べ直し、変わっていない写真の結果は使う。
    /// 日時を持たない写真は、保存した時も今も持たなければ変わっていない扱いにする
    @Test(arguments: [
        // 写真 "b" が消えた
        ([0, nil] as [Double?], ["a"], [] as [String]),
        // 写真 "a" を変えた (日時が 1 秒進んだ)
        ([1, 0], ["a", "b"], ["a"]),
        // 写真 "b" が日時を持たなくなった
        ([0, nil], ["a", "b"], ["b"]),
    ])
    func changedOrRemovedPhotosAreDiscarded(modifiedSeconds: [Double?], identifiers: [String], reloaded: [String]) async throws {
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: [photo(identifier: "a"), photo(identifier: "b")])
        let relaunched = PhotoFacesStore(fileURL: fileURL)
        await relaunched.prepare(
            photos: zip(identifiers, modifiedSeconds).map { photo(identifier: $0, modifiedSeconds: $1) }, version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        for identifier in identifiers {
            _ = try await relaunched.faces(assetLocalIdentifier: identifier) {
                recorder.record(assetLocalIdentifier: $0)
                return []
            }
        }
        #expect(recorder.recorded == reloaded)
    }

    /// 日時を持たない写真同士は、変わっていない扱いで保存した結果を使う
    @Test func photosWithoutModificationDateAreReused() async throws {
        let photos = [photo(identifier: "a", modifiedSeconds: nil), photo(identifier: "b", modifiedSeconds: nil)]
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: photos)
        let relaunched = PhotoFacesStore(fileURL: fileURL)
        await relaunched.prepare(photos: photos, version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        _ = try await relaunched.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded.isEmpty)
    }

    /// 版 (顔を調べる画像の長辺・モデル・保存の形) が違う結果は全部捨てて調べ直し、保存するとファイルも今の版になる
    @Test(arguments: [
        PhotoFacesVersion(format: 1, faceModel: currentPhotoFacesVersion.faceModel, facePhotoLongEdgePixels: 2048),
        PhotoFacesVersion(format: 1, faceModel: "another model", facePhotoLongEdgePixels: facePhotoLongEdgePixels),
        PhotoFacesVersion(format: 2, faceModel: currentPhotoFacesVersion.faceModel, facePhotoLongEdgePixels: facePhotoLongEdgePixels),
    ])
    func otherVersionIsDiscarded(otherVersion: PhotoFacesVersion) async throws {
        let photos = [photo(identifier: "a"), photo(identifier: "b")]
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: photos)
        let relaunched = PhotoFacesStore(fileURL: fileURL)
        await relaunched.prepare(photos: photos, version: otherVersion)
        let recorder = CallRecorder()
        _ = try await relaunched.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        try await relaunched.save()
        #expect(recorder.recorded == ["a"])
        #expect(
            try PropertyListDecoder().decode(SavedPhotoFaces.self, from: Data(contentsOf: fileURL))
                == SavedPhotoFaces(
                    version: otherVersion, entries: ["a": SavedPhotoFacesEntry(modificationDate: photos[0].modificationDate, faces: [])]))
    }

    /// 読めないファイル (壊れたファイル・保存の形を変える前のファイル) は使わずに調べ直し、保存すると読めるファイルに置き換える
    @Test func unreadableFileIsReplaced() async throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a property list".utf8).write(to: fileURL)
        let store = PhotoFacesStore(fileURL: fileURL)
        await store.prepare(photos: [photo(identifier: "a")], version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        _ = try await store.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded == ["a"])
        try await store.save()
        #expect(try PropertyListDecoder().decode(SavedPhotoFaces.self, from: Data(contentsOf: fileURL)).entries.keys.sorted() == ["a"])
    }

    /// 保存した顔の 1 つを、顔の数値をバイト列のまま読み書きする形。DetectedFace と同じキーを持つ
    private struct SavedFaceBytes: Codable {
        /// 顔が写っている写真の識別子
        let assetLocalIdentifier: String
        /// 顔の数値を並べたバイト列
        let feature: Data
        /// 写真の中の顔の枠
        let boundingBox: CGRect
        /// 顔の枠の長い辺のピクセル数
        let sidePixels: Double
    }

    /// 顔の数値を featureByteCount バイトの 0 にした、保存した顔 1 つ
    private func savedFace(featureByteCount: Int) throws -> Data {
        try PropertyListEncoder().encode(
            SavedFaceBytes(assetLocalIdentifier: "a", feature: Data(count: featureByteCount), boundingBox: CGRect(x: 0, y: 0, width: 1, height: 1), sidePixels: 64))
    }

    /// 顔の数値 128 個は、1 つのバイト列 (1 つにつき 4 バイト) として保存し、読み戻すと同じ数値に戻る (負の数・小さな数・大きな数を含む)
    @Test func detectedFaceFeatureIsSavedAsOneByteSequence() throws {
        let saved = DetectedFace(
            assetLocalIdentifier: "a",
            // 128: SFace が返す顔の数値の個数
            feature: (0..<128).map { [Float(-0.5), 1e-7, Float.greatestFiniteMagnitude, Float($0) / 128][$0 % 4] },
            boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4), sidePixels: 307.2)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(saved)
        #expect(try PropertyListDecoder().decode(DetectedFace.self, from: data) == saved)
        #expect(try PropertyListDecoder().decode(SavedFaceBytes.self, from: data).feature.count == 128 * MemoryLayout<Float>.size)
    }

    /// 顔の数値のバイト数が 4 の倍数でない保存は、途中まで読まずに読めないとする (そのファイルは捨てて調べ直す)
    @Test(arguments: [1, 5, 511])
    func detectedFaceWithBrokenFeatureIsUnreadable(byteCount: Int) throws {
        #expect(throws: DecodingError.self) { try PropertyListDecoder().decode(DetectedFace.self, from: try savedFace(featureByteCount: byteCount)) }
    }

    /// 顔の数値のバイト数が 4 の倍数なら読める (上の読めない場合と隣り合う長さ)
    @Test(arguments: [0, 4, 512])
    func detectedFaceWithWholeFeatureIsReadable(byteCount: Int) throws {
        #expect(
            try PropertyListDecoder().decode(DetectedFace.self, from: try savedFace(featureByteCount: byteCount)).feature
                == Array(repeating: 0, count: byteCount / MemoryLayout<Float>.size))
    }

    /// 保存したファイルのディレクトリは端末のバックアップから外す
    @Test func directoryIsExcludedFromBackup() async throws {
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: [photo(identifier: "a"), photo(identifier: "b")])
        #expect(try fileURL.deletingLastPathComponent().resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    /// 調べ損ねた写真 (load が投げた) は覚えずに、次は調べ直す
    @Test func failedLoadIsNotRemembered() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        await store.prepare(photos: [photo(identifier: "a")], version: currentPhotoFacesVersion)
        await #expect(throws: CocoaError.self) {
            try await store.faces(assetLocalIdentifier: "a") { _ in throw CocoaError(.fileReadUnknown) }
        }
        let recorder = CallRecorder()
        _ = try await store.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded == ["a"])
    }

    /// 調べている間に写真が変わった・調べ方の版が変わった・消えた時は、調べ始めた時の結果を覚えず、次に調べ直す。
    /// 変わっていない時は、調べている間に prepare が呼ばれても覚える
    @Test(
        arguments: [
            // 写真 "a" を変えた (日時が 1 秒進んだ)
            (["a"], 1.0, currentPhotoFacesVersion, ["a"]),
            // 顔を調べる画像の長辺を変えた
            (["a"], 0.0, PhotoFacesVersion(format: 1, faceModel: currentPhotoFacesVersion.faceModel, facePhotoLongEdgePixels: 2048), ["a"]),
            // 写真 "a" が消えた
            ([], 0.0, currentPhotoFacesVersion, ["a"]),
            // 何も変わっていない
            (["a"], 0.0, currentPhotoFacesVersion, []),
        ] as [([String], Double, PhotoFacesVersion, [String])])
    func resultIsNotRememberedWhenPhotoChangesDuringLoad(
        identifiers: [String], modifiedSeconds: Double, versionDuringLoad: PhotoFacesVersion, reloaded: [String]
    ) async throws {
        let store = PhotoFacesStore(fileURL: nil)
        await store.prepare(photos: [photo(identifier: "a")], version: currentPhotoFacesVersion)
        _ = try await store.faces(assetLocalIdentifier: "a") { [self] identifier in
            await store.prepare(
                photos: identifiers.map { photo(identifier: $0, modifiedSeconds: modifiedSeconds) },
                version: versionDuringLoad)
            return [face(assetLocalIdentifier: identifier)]
        }
        let recorder = CallRecorder()
        _ = try await store.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded == reloaded)
    }

    /// prepare を呼ぶ前は覚えず、保存もしない (今の写真に合わせていない結果を残さないため)
    @Test func nothingIsRememberedBeforePrepare() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        let recorder = CallRecorder()
        for _ in 0..<2 {
            _ = try await store.faces(assetLocalIdentifier: "a") {
                recorder.record(assetLocalIdentifier: $0)
                return []
            }
        }
        try await store.save()
        #expect(recorder.recorded == ["a", "a"])
        #expect(!FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
    }

    /// 消すとファイルと覚えた結果が無くなり、次に prepare するまでは覚えない (消す前から調べていた写真の結果を書き戻さないため)。ファイルが無い時に消しても成功する
    @Test func deleteRemovesFileAndMemory() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        try await saveFacesOfAAndB(store: store, photos: [photo(identifier: "a"), photo(identifier: "b")])
        try await store.delete()
        #expect(!FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
        let recorder = CallRecorder()
        _ = try await store.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        try await store.save()
        #expect(recorder.recorded == ["a"])
        #expect(!FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
        try await store.delete()
    }

    /// 調べている間に保存した顔の情報を消した時 (設定の「保存した顔の情報を削除」) は、調べ始めた時の結果を覚えず、保存してもファイルを書き戻さない。
    /// 次に prepare した後は、その写真を調べ直す
    @Test func resultIsNotRememberedWhenDeletedDuringLoad() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        let photos = [photo(identifier: "a")]
        await store.prepare(photos: photos, version: currentPhotoFacesVersion)
        _ = try await store.faces(assetLocalIdentifier: "a") { [self] identifier in
            try await store.delete()
            return [face(assetLocalIdentifier: identifier)]
        }
        try await store.save()
        #expect(!FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
        await store.prepare(photos: photos, version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        _ = try await store.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded == ["a"])
    }

    /// 設定の削除の操作 (deleteSavedFaceDataReturningError) は、消せた時に理由を返さず (nil)、ファイルが無くなる
    @Test func settingsDeletionReturnsNoErrorAndRemovesFile() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        try await saveFacesOfAAndB(store: store, photos: [photo(identifier: "a"), photo(identifier: "b")])
        #expect(await deleteSavedFaceDataReturningError(photoFacesStore: store) == nil)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
    }

    /// 設定の削除の操作は、ファイルを消せない時 (置き場が書き込めない) に理由の説明を返し、ファイルは残る (設定に留まりアラートで理由を出す分岐)
    @Test func settingsDeletionReturnsErrorWhenFileCannotBeRemoved() async throws {
        let store = PhotoFacesStore(fileURL: fileURL)
        try await saveFacesOfAAndB(store: store, photos: [photo(identifier: "a"), photo(identifier: "b")])
        let directory = fileURL.deletingLastPathComponent().path(percentEncoded: false)
        // 0o555: 読めるが書けない置き場にし、中のファイルを消せなくする。0o755 は終わった後に一時ディレクトリを片付けられるよう戻す値
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory) }

        let errorDescription = await deleteSavedFaceDataReturningError(photoFacesStore: store)

        #expect(errorDescription != nil && errorDescription?.isEmpty == false)
        #expect(FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
    }

    /// 保存の形の版 1 で書いたファイル (写真 "a" に顔 1 つ、写真 "b" に顔が無い) を、今の型で同じ値に読める。
    /// 保存する値の形を変えるとこのテストが落ちる。その時は currentPhotoFacesVersion.format を上げ (前の形のファイルを読まずに捨てるため)、この見本を新しい形で書き直す
    @Test func formatOneFileIsReadable() throws {
        #expect(currentPhotoFacesVersion.format == 1)
        // 顔の数値 [1, 0] を Float の 4 バイトずつ (リトルエンディアン) 並べたバイト列の base64 は AACAPwAAAAA=。枠は [[x, y], [幅, 高さ]]
        let formatOneFile = """
            <?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
              <key>version</key>
              <dict>
                <key>format</key><integer>1</integer>
                <key>faceModel</key><string>\(currentPhotoFacesVersion.faceModel)</string>
                <key>facePhotoLongEdgePixels</key><integer>\(currentPhotoFacesVersion.facePhotoLongEdgePixels)</integer>
              </dict>
              <key>entries</key>
              <dict>
                <key>a</key>
                <dict>
                  <key>modificationDate</key><date>2026-01-01T00:00:00Z</date>
                  <key>faces</key>
                  <array>
                    <dict>
                      <key>assetLocalIdentifier</key><string>a</string>
                      <key>feature</key><data>AACAPwAAAAA=</data>
                      <key>boundingBox</key><array><array><real>0.1</real><real>0.2</real></array><array><real>0.2</real><real>0.2</real></array></array>
                      <key>sidePixels</key><real>204.8</real>
                    </dict>
                  </array>
                </dict>
                <key>b</key>
                <dict>
                  <key>faces</key><array/>
                </dict>
              </dict>
            </dict>
            </plist>
            """
        #expect(
            try PropertyListDecoder().decode(SavedPhotoFaces.self, from: Data(formatOneFile.utf8))
                == SavedPhotoFaces(
                    version: currentPhotoFacesVersion,
                    entries: [
                        "a": SavedPhotoFacesEntry(modificationDate: photo(identifier: "a").modificationDate, faces: [face(assetLocalIdentifier: "a")]),
                        "b": SavedPhotoFacesEntry(modificationDate: nil, faces: []),
                    ]))
    }

    /// アプリに同梱した顔のモデルの重みが、currentPhotoFacesVersion.faceModel の名前のモデル (SFace の 2021dec を fp16 に変換したもの) の重みと同じ。
    /// モデルを替えるとこのテストが落ちる。その時は faceModel を新しいモデルの名前に変え (前のモデルで調べた結果を捨てるため)、この名前と SHA-256 を書き直す
    @Test func bundledFaceModelIsTheVersionedModel() throws {
        #expect(currentPhotoFacesVersion.faceModel == "face_recognition_sface_2021dec fp16")
        // SyashinDeFurikaeru/Models/SFace.mlpackage の Data/com.apple.CoreML/weights/weight.bin を shasum -a 256 で求めた値 (Xcode はコンパイルした SFace.mlmodelc の weights/weight.bin にそのまま入れる)
        #expect(
            SHA256.hash(data: try Data(contentsOf: try #require(Bundle.main.url(forResource: "SFace", withExtension: "mlmodelc")).appending(path: "weights/weight.bin"))).map { String(format: "%02x", $0) }.joined()
                == "97b7c06ffa35068a66418e3d8df60ef511d480775cc2eb6f80cf219e56c6267a")
    }

    /// ファイルに保存しない置き場 (fileURL が nil) は、prepare の後は覚えて読み直さず、保存しても何も書かない
    @Test func memoryOnlyStoreRemembersWithoutFile() async throws {
        let store = PhotoFacesStore(fileURL: nil)
        await store.prepare(photos: [photo(identifier: "a")], version: currentPhotoFacesVersion)
        let recorder = CallRecorder()
        for _ in 0..<2 {
            _ = try await store.faces(assetLocalIdentifier: "a") {
                recorder.record(assetLocalIdentifier: $0)
                return []
            }
        }
        try await store.save()
        #expect(recorder.recorded == ["a"])
    }
}
