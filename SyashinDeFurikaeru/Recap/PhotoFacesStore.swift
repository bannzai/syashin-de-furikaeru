import Foundation

/// 顔の調べ方の版。保存した結果は、今の調べ方と版が違えば使わずに捨てる (モデルや読む画像の大きさを変えた後に、古い調べ方の顔を束ねないため)
nonisolated struct PhotoFacesVersion: Codable, Equatable, Sendable {
    /// 保存の形の版。SavedPhotoFaces・SavedPhotoFacesEntry・DetectedFace の保存する値を変えた時に上げる
    let format: Int
    /// 顔の数値を求めたモデルの名前と版
    let faceModel: String
    /// 顔を調べた画像の長辺のピクセル数 (facePhotoLongEdgePixels)
    let facePhotoLongEdgePixels: Int
    /// 顔があるかを先に見た画像の長辺のピクセル数 (RecapTuning.faceGateLongEdgePixels)。先に見て顔が無いとした写真は、顔の無い写真として保存するため版に入れる
    let faceGateLongEdgePixels: Int
}

/// 今のアプリの調べ方で、顔があるかを先に見る画像の長辺を faceGateLongEdgePixels にした時の版
nonisolated func currentPhotoFacesVersion(faceGateLongEdgePixels: Int) -> PhotoFacesVersion {
    PhotoFacesVersion(
        // 1: 最初の保存の形
        format: 1,
        // アプリに同梱した SFace の配布元のファイル名と、変換した時の数値の精度 (assets/CREDITS.md)。モデルを替えた時に変える
        faceModel: "face_recognition_sface_2021dec fp16",
        facePhotoLongEdgePixels: facePhotoLongEdgePixels,
        faceGateLongEdgePixels: faceGateLongEdgePixels
    )
}

/// 写真 1 枚の顔を調べた結果として端末に保存する値
nonisolated struct SavedPhotoFacesEntry: Codable, Equatable, Sendable {
    /// 調べた時の、写真を最後に変えた日時 (PHAsset.modificationDate)。写真の今の日時と違えば、写真が変わったとして捨てる
    let modificationDate: Date?
    /// 見つけた顔。顔の無い写真は空 (空も「顔が無い」という結果として保存し、次に開いた時に調べ直さない)
    let faces: [DetectedFace]
}

/// 写真ごとの顔を調べた結果の一覧として、端末にファイル 1 つで保存する値
nonisolated struct SavedPhotoFaces: Codable, Equatable, Sendable {
    /// 結果を求めた調べ方の版
    let version: PhotoFacesVersion
    /// 写真ライブラリの識別子 (PHAsset.localIdentifier) ごとの結果
    var entries: [String: SavedPhotoFacesEntry]
}

/// 写真ごとの顔を調べた結果を覚え、fileURL がある時は端末のファイルに保存する置き場。
/// 次にアプリを開いた時に、調べ終えた写真を調べ直さないために使う。ファイルは端末のバックアップから外し、端末の外へ送らない。
/// fileURL が nil の時はアプリが動いている間だけ覚える (開発者メニューの「開くまでの時間を測る」とテスト)
actor PhotoFacesStore {
    /// 保存するファイルの場所。nil の時はファイルに保存しない
    let fileURL: URL?
    /// 覚えている結果。prepare を呼ぶまでは nil
    private var saved: SavedPhotoFaces?
    /// 最後に prepare で渡された写真の、識別子ごとの最後に変えた日時。新しく調べた結果に付けて保存する
    private var modificationDates: [String: Date?] = [:]
    /// ファイルに書いていない変更があるか
    private var hasUnsavedChanges = false

    /// fileURL に保存する置き場にする。actor には memberwise initializer が生成されないため書いている
    init(fileURL: URL?) {
        self.fileURL = fileURL
    }

    /// アプリが使う置き場。Application Support の下の PhotoFaces ディレクトリの faces.plist
    static func applicationSupport() -> PhotoFacesStore {
        PhotoFacesStore(fileURL: URL.applicationSupportDirectory.appending(path: "PhotoFaces/faces.plist", directoryHint: .notDirectory))
    }

    /// 写真ライブラリの今の写真 photos と、今の調べ方の版 version に合わせて、覚えている結果を整える。
    /// 初めて呼んだ時はファイルを読む (読めないファイル・版の違うファイルは使わない)。版が違えば全部を、photos に無い写真と最後に変えた日時が違う写真は、その分を捨てる。
    /// 同じ photos と version で何度呼んでも同じ結果になる
    func prepare(photos: [LibraryPhoto], version: PhotoFacesVersion) {
        if saved == nil, let fileURL, let data = try? Data(contentsOf: fileURL) {
            // 読めないファイル (保存の形を変える前の形を含む) は、版の違うファイルと同じく捨てて調べ直す
            saved = try? PropertyListDecoder().decode(SavedPhotoFaces.self, from: data)
            hasUnsavedChanges = saved == nil
        }
        // 版の違うファイルは丸ごと捨てる
        let sameVersionEntries = saved?.version == version ? saved?.entries : nil
        hasUnsavedChanges = hasUnsavedChanges || (saved != nil && sameVersionEntries == nil)
        modificationDates = Dictionary(photos.map { ($0.localIdentifier, $0.modificationDate) }, uniquingKeysWith: { first, _ in first })
        // [:]: 読めたファイルが無いか版が違う時は、覚えている結果が無いところから始める。
        // false: photos に無い写真 (消えた・今年の写真でなくなった) の結果は捨てる
        let keptEntries = (sameVersionEntries ?? [:]).filter { identifier, entry in modificationDates[identifier].map { $0 == entry.modificationDate } ?? false }
        hasUnsavedChanges = hasUnsavedChanges || keptEntries.count != (sameVersionEntries?.count ?? 0)
        saved = SavedPhotoFaces(version: version, entries: keptEntries)
    }

    /// assetLocalIdentifier の写真の顔を、覚えていればそれを返し、覚えていなければ load で調べて覚える。
    /// load が投げた時は覚えずにそのエラーを投げる (次に頼まれた時に調べ直すため)。load はこの actor の外で動かし、違う写真の load どうしは同時に動く。
    /// prepare を呼ぶ前は覚えず、毎回 load で調べる。load の間に prepare か delete が呼ばれ、写真の最後に変えた日時か調べ方の版が変わった時も覚えない
    /// (変わる前の写真・前の調べ方の結果を、変わった後の結果として保存しないため)
    func faces(assetLocalIdentifier: String, load: @Sendable (String) async throws -> [DetectedFace]) async throws -> [DetectedFace] {
        if let known = saved?.entries[assetLocalIdentifier] {
            return known.faces
        }
        let versionAtLoad = saved?.version
        let modificationDateAtLoad = modificationDates[assetLocalIdentifier]
        let faces = try await loadFacesOutsideActor(assetLocalIdentifier: assetLocalIdentifier, load: load)
        guard saved != nil, saved?.version == versionAtLoad, modificationDates[assetLocalIdentifier] == modificationDateAtLoad else { return faces }
        saved?.entries[assetLocalIdentifier] = SavedPhotoFacesEntry(modificationDate: modificationDateAtLoad ?? nil, faces: faces)
        hasUnsavedChanges = true
        return faces
    }

    /// 覚えている結果を fileURL に書き、前の内容を置き換える。書いていない変更が無い時と fileURL が nil の時は何もしない
    func save() throws {
        guard hasUnsavedChanges, let fileURL, let saved else { return }
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // ファイルを置き換える操作で resource value が戻ることがあるため、保存のたびにディレクトリへ付け直す (https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup)
        try (directory as NSURL).setResourceValue(true, forKey: .isExcludedFromBackupKey)
        let encoder = PropertyListEncoder()
        // binary: 顔の数値 (1 つの顔に 128 個) を、XML や JSON の文字より小さく書くため
        encoder.outputFormat = .binary
        // .atomic は別の名前のファイルに書き終えてから置き換えるため、書く途中でアプリが終わっても前のファイルが残る
        try encoder.encode(saved).write(to: fileURL, options: .atomic)
        hasUnsavedChanges = false
    }

    /// 覚えている結果とファイルを消す。ファイルが無い時も成功する。
    /// 消した後に調べ終えた写真の結果は、次に prepare を呼んだ後から覚える (設定の「保存した顔の情報を削除」の後に、調べている途中の結果を書き戻さないため)
    func delete() throws {
        saved = nil
        modificationDates = [:]
        hasUnsavedChanges = false
        guard let fileURL else { return }
        do {
            try FileManager.default.removeItem(at: fileURL)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}

/// load(assetLocalIdentifier) を呼んだ側の actor の外で呼び、その結果を返す。
/// 呼んだ側の actor の外にするのは、PhotoFacesStore の中で呼ぶと写真の読み出しと顔の計算が 1 枚ずつしか進まないため (loadOutsideActor と同じ理由)
@concurrent nonisolated private func loadFacesOutsideActor(
    assetLocalIdentifier: String,
    load: @Sendable (String) async throws -> [DetectedFace]
) async throws -> [DetectedFace] {
    try await load(assetLocalIdentifier)
}
