import Foundation

/// 年ごとの評価の一覧 (YearEvaluations) を、directory の下に年ごとの JSON ファイル 1 つ (<年>.json) で保存・読み出し・削除する置き場。
/// 追加は読み出してから書き戻すため、同時に追加しても評価が消えないよう actor にして 1 件ずつ処理する
actor YearEvaluationsStore {
    /// 保存したファイルの year が、読み出しを頼んだ年と違った時のエラー
    struct YearMismatchError: Error, Equatable {
        /// 読み出しを頼んだ年
        let requestedYear: Int
        /// ファイルに書かれていた年
        let storedYear: Int
    }

    /// 年ごとのファイルを置くディレクトリ。端末のバックアップから外す (documents/DIRECTION.md「決めたこと」2026-12-05 の評価の保存先の行)
    let directory: URL

    /// directory を置き場にする。actor には memberwise initializer が生成されないため書いている
    init(directory: URL) {
        self.directory = directory
    }

    /// アプリが使う置き場。Application Support の下の YearEvaluations ディレクトリ
    static func applicationSupport() -> YearEvaluationsStore {
        YearEvaluationsStore(directory: URL.applicationSupportDirectory.appending(path: "YearEvaluations", directoryHint: .isDirectory))
    }

    /// year の評価の一覧を返す。ファイルが無い年は評価が 0 件の一覧を返し、読めないファイルはエラーを投げる
    func load(year: Int) throws -> YearEvaluations {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL(year: year))
        } catch CocoaError.fileReadNoSuchFile {
            return YearEvaluations(year: year, evaluations: [])
        }
        let stored = try JSONDecoder().decode(YearEvaluations.self, from: data)
        guard stored.year == year else {
            throw YearMismatchError(requestedYear: year, storedYear: stored.year)
        }
        return stored
    }

    /// year の一覧に evaluation を足して保存し、保存した一覧を返す。同じ写真 (同じ assetLocalIdentifier) の評価が既にあれば、その位置で新しい方に置き換える。
    /// 既存のファイルが読めない時は上書きせずにエラーを投げる
    @discardableResult
    func add(evaluation: PhotoEvaluation, year: Int) throws -> YearEvaluations {
        var yearEvaluations = try load(year: year)
        if let index = yearEvaluations.evaluations.firstIndex(where: { $0.assetLocalIdentifier == evaluation.assetLocalIdentifier }) {
            yearEvaluations.evaluations[index] = evaluation
        } else {
            yearEvaluations.evaluations.append(evaluation)
        }
        try save(yearEvaluations: yearEvaluations)
        return yearEvaluations
    }

    /// year のファイルを消す。ファイルが無い時も成功する
    func delete(year: Int) throws {
        do {
            try FileManager.default.removeItem(at: fileURL(year: year))
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    /// yearEvaluations をその年のファイルに書き、前の内容を置き換える。directory が無ければ作る
    private func save(yearEvaluations: YearEvaluations) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // ファイルを置き換える操作で resource value が戻ることがあるため、保存のたびにディレクトリへ付け直す (https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup)
        try (directory as NSURL).setResourceValue(true, forKey: .isExcludedFromBackupKey)
        // .atomic は別の名前のファイルに書き終えてから置き換えるため、書く途中でアプリが終わっても前のファイルが残る
        try JSONEncoder().encode(yearEvaluations).write(to: fileURL(year: yearEvaluations.year), options: .atomic)
    }

    /// year の評価を置くファイルの場所を返す
    private func fileURL(year: Int) -> URL {
        directory.appending(path: "\(year).json", directoryHint: .notDirectory)
    }
}
