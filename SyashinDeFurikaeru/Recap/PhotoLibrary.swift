import Foundation
import Photos

/// 写真へのアクセスの許可の状態
nonisolated enum PhotoLibraryAccess: Equatable, Sendable {
    /// すべての写真を読める
    case authorized
    /// 利用者が選んだ写真だけを読める
    case limited
    /// 読めない (利用者が拒否した、または機能制限で許可を出せない)
    case denied
    /// まだ許可を求めていない
    case notDetermined
}

/// 写真ライブラリから、候補と行った場所を選ぶための情報を読み出す相手。アプリは PhotoKitLibrary を、テストと開発者メニューは見本の一覧を返す実装を渡す
nonisolated protocol PhotoLibrary: Sendable {
    /// 写真へのアクセスの許可の今の状態を返す。許可を求めるダイアログは出さない
    func access() -> PhotoLibraryAccess
    /// calendar で数えて year 年に撮った写真 (動画を含まない) の情報を返す。読めない時は空の一覧を返す
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto]
}

/// PhotoKit から読み出す PhotoLibrary
nonisolated struct PhotoKitLibrary: PhotoLibrary {
    /// 写真の情報を読むため readWrite の段階で聞く (addOnly は追加だけの段階で、選んだ写真だけの状態を持たない)
    func access() -> PhotoLibraryAccess {
        photoLibraryAccess(status: PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    /// 「選んだ写真だけ」の時は、PhotoKit の取得が返す写真 (選ばれた写真だけになる見込み。実機では未確認) をそのまま返す
    func photos(year: Int, calendar: Calendar) async -> [LibraryPhoto] {
        guard let start = calendar.date(from: DateComponents(year: year)),
            let end = calendar.date(from: DateComponents(year: year + 1))
        else { return [] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@", start as NSDate, end as NSDate)
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        return (0..<assets.count).compactMap { index in
            let asset = assets.object(at: index)
            guard let creationDate = asset.creationDate else { return nil }
            return LibraryPhoto(
                localIdentifier: asset.localIdentifier,
                creationDate: creationDate,
                isFavorite: asset.isFavorite,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
                location: asset.location.map { PhotoCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
            )
        }
    }
}

/// PhotoKit の許可の状態 status を、アプリが扱う許可の状態に対応付ける
nonisolated func photoLibraryAccess(status: PHAuthorizationStatus) -> PhotoLibraryAccess {
    switch status {
    case .authorized: .authorized
    case .limited: .limited
    case .notDetermined: .notDetermined
    // restricted は機能制限で利用者が許可を出せない状態で、アプリから見ると読めない点で拒否と同じため denied にまとめる
    case .denied, .restricted: .denied
    // 今後 PhotoKit に足される状態は、読めるかが分からないため読まない側に倒す
    @unknown default: .denied
    }
}

/// library から year 年の写真の情報を読み出し、selectCandidates で PCC に渡す候補の識別子を選ぶ。写真へのアクセスの許可が無い時 (拒否・未決定) は読み出さずに空の一覧を返す
nonisolated func loadCandidates(library: some PhotoLibrary, tuning: RecapTuning, year: Int, calendar: Calendar) async -> [String] {
    switch library.access() {
    case .authorized, .limited:
        await selectCandidates(photos: library.photos(year: year, calendar: calendar), tuning: tuning, year: year, calendar: calendar)
    case .denied, .notDetermined:
        []
    }
}
