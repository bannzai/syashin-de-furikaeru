import Foundation

/// 開発者メニューで変えた調整する値 (RecapTuning を JSON にしたもの) を保存する、UserDefaults のキー
nonisolated let savedRecapTuningUserDefaultsKey = "savedRecapTuning"

/// アプリの処理が使う調整する値を返す。開発者メニューを入れたビルドでは開発者メニューで保存した値、入れていないビルドでは RecapTuning.standard
func currentRecapTuning() -> RecapTuning {
    currentRecapTuning(userDefaults: .standard, hasDeveloperMenu: hasDeveloperMenu)
}

/// アプリの処理が使う調整する値を返す。userDefaults は開発者メニューで変えた値を保存してある場所。
/// hasDeveloperMenu が false の時 (開発者メニューの無いビルド) は、保存してある値を見ずに RecapTuning.standard を返す
/// (開発者メニューのあるビルドで値を変えた端末に、開発者メニューの無いビルドを上書きで入れた時に、戻す手段の無い値を使い続けないため)
nonisolated func currentRecapTuning(userDefaults: UserDefaults, hasDeveloperMenu: Bool) -> RecapTuning {
    guard hasDeveloperMenu else {
        return .standard
    }
    return savedRecapTuning(userDefaults: userDefaults) ?? .standard
}

/// userDefaults に保存してある調整する値を返す。保存していない時と、今の RecapTuning の形で読めない時 (値を足した後の古い保存等) は nil
nonisolated func savedRecapTuning(userDefaults: UserDefaults) -> RecapTuning? {
    userDefaults.data(forKey: savedRecapTuningUserDefaultsKey).flatMap { try? JSONDecoder().decode(RecapTuning.self, from: $0) }
}

/// recapTuning を、開発者メニューで変えた調整する値として userDefaults に保存する。前に保存した値は上書きされる
nonisolated func save(recapTuning: RecapTuning, userDefaults: UserDefaults) throws {
    userDefaults.set(try JSONEncoder().encode(recapTuning), forKey: savedRecapTuningUserDefaultsKey)
}

/// 開発者メニューで変えた recapTuning を userDefaults に残す。RecapTuning.standard と同じ値の時は保存せず、保存した値を消す
/// (既定と同じ値を保存すると、後のビルドで RecapTuning.standard を決め直しても、その端末だけ古い既定を使い続けるため)
nonisolated func store(recapTuning: RecapTuning, userDefaults: UserDefaults) throws {
    guard recapTuning != .standard else {
        removeSavedRecapTuning(userDefaults: userDefaults)
        return
    }
    try save(recapTuning: recapTuning, userDefaults: userDefaults)
}

/// 開発者メニューの整数の入力欄に入れた value を、保存する値にする。minimum より小さい値は minimum にする
nonisolated func tuningInputValue(value: Int, minimum: Int) -> Int {
    max(value, minimum)
}

/// 開発者メニューの小数の入力欄に入れた value を、保存する値にする。minimum より小さい値は minimum にする
nonisolated func tuningInputValue(value: Double, minimum: Double) -> Double {
    max(value, minimum)
}

/// userDefaults に保存した調整する値を消し、RecapTuning.standard に戻す。保存していない時は何もしない
nonisolated func removeSavedRecapTuning(userDefaults: UserDefaults) {
    userDefaults.removeObject(forKey: savedRecapTuningUserDefaultsKey)
}
