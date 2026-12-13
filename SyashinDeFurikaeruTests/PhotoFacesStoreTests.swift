import CoreGraphics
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

    /// アプリの今の調べ方で、先に見る画像の長辺を 512 にした時の版 (アプリの既定と同じ)
    private let version = currentPhotoFacesVersion(faceGateLongEdgePixels: 512)

    /// store から、写真 "a" に顔 1 つ・写真 "b" に顔が無い結果を調べて覚えさせ、保存する
    private func saveFacesOfAAndB(store: PhotoFacesStore, photos: [LibraryPhoto]) async throws {
        await store.prepare(photos: photos, version: version)
        _ = try await store.faces(assetLocalIdentifier: "a") { [self] in [face(assetLocalIdentifier: $0)] }
        _ = try await store.faces(assetLocalIdentifier: "b") { _ in [] }
        try await store.save()
    }

    /// 保存した結果は、次に開いた時 (同じファイルの新しい置き場) に、顔の無い写真の結果も含めて読み直さずに返す
    @Test func savedFacesAreReusedAfterRelaunch() async throws {
        let photos = [photo(identifier: "a"), photo(identifier: "b")]
        try await saveFacesOfAAndB(store: PhotoFacesStore(fileURL: fileURL), photos: photos)
        let relaunched = PhotoFacesStore(fileURL: fileURL)
        await relaunched.prepare(photos: photos, version: version)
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
            photos: zip(identifiers, modifiedSeconds).map { photo(identifier: $0, modifiedSeconds: $1) }, version: version)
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
        await relaunched.prepare(photos: photos, version: version)
        let recorder = CallRecorder()
        _ = try await relaunched.faces(assetLocalIdentifier: "a") {
            recorder.record(assetLocalIdentifier: $0)
            return []
        }
        #expect(recorder.recorded.isEmpty)
    }

    /// 版 (先に見る画像の長辺・顔を調べる画像の長辺・モデル・保存の形) が違う結果は全部捨てて調べ直し、保存するとファイルも今の版になる
    @Test(arguments: [
        currentPhotoFacesVersion(faceGateLongEdgePixels: 256),
        PhotoFacesVersion(format: 1, faceModel: "face_recognition_sface_2021dec fp16", facePhotoLongEdgePixels: 2048, faceGateLongEdgePixels: 512),
        PhotoFacesVersion(format: 1, faceModel: "another model", facePhotoLongEdgePixels: facePhotoLongEdgePixels, faceGateLongEdgePixels: 512),
        PhotoFacesVersion(format: 2, faceModel: "face_recognition_sface_2021dec fp16", facePhotoLongEdgePixels: facePhotoLongEdgePixels, faceGateLongEdgePixels: 512),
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
        await store.prepare(photos: [photo(identifier: "a")], version: version)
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
        await store.prepare(photos: [photo(identifier: "a")], version: version)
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
            (["a"], 1.0, 512, ["a"]),
            // 先に見る画像の長辺を変えた
            (["a"], 0.0, 0, ["a"]),
            // 写真 "a" が消えた
            ([], 0.0, 512, ["a"]),
            // 何も変わっていない
            (["a"], 0.0, 512, []),
        ] as [([String], Double, Int, [String])])
    func resultIsNotRememberedWhenPhotoChangesDuringLoad(
        identifiers: [String], modifiedSeconds: Double, faceGateLongEdgePixels: Int, reloaded: [String]
    ) async throws {
        let store = PhotoFacesStore(fileURL: nil)
        await store.prepare(photos: [photo(identifier: "a")], version: version)
        _ = try await store.faces(assetLocalIdentifier: "a") { [self] identifier in
            await store.prepare(
                photos: identifiers.map { photo(identifier: $0, modifiedSeconds: modifiedSeconds) },
                version: currentPhotoFacesVersion(faceGateLongEdgePixels: faceGateLongEdgePixels))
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

    /// ファイルに保存しない置き場 (fileURL が nil) は、prepare の後は覚えて読み直さず、保存しても何も書かない
    @Test func memoryOnlyStoreRemembersWithoutFile() async throws {
        let store = PhotoFacesStore(fileURL: nil)
        await store.prepare(photos: [photo(identifier: "a")], version: version)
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
