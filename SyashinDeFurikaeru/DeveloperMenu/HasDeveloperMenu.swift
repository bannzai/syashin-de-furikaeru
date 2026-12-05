/// このビルドに開発者メニューが入っているか。DEBUG の条件が付いたビルド (手元のビルドと、配布の時に開発者メニューを指定した TestFlight のビルド) でだけ true になる。
/// App Store の審査に出すビルドには入れない (.claude/rules/debug-menu-for-verification.md)
nonisolated var hasDeveloperMenu: Bool {
    #if DEBUG
        true
    #else
        false
    #endif
}
