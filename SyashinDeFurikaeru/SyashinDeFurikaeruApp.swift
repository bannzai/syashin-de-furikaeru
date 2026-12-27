import SwiftUI

/// アプリの入口。最初の画面 (RootView) を 1 つのウィンドウに出す
@main
struct SyashinDeFurikaeruApp: App {
    /// 画面を出す前に、同梱した書体を名前で引けるようにし、前に共有シートを開いたまま、または動画を書き出している途中で終わった時に残った、まとめの画像と振り返りの動画を消し、
    /// 前の版が端末に保存した顔の情報を消す (この版は顔を調べず、プライバシーポリシーにも顔の情報を書いていないため。issue #141)
    init() {
        registerRecapFonts()
        removeLeftoverSharedRecapFiles(directory: .temporaryDirectory)
        removeLeftoverPhotoFaces(applicationSupportDirectory: .applicationSupportDirectory)
    }

    /// 最初の画面を出すウィンドウ。単体テストを動かすためにアプリが起動された時 (DEBUG の条件が付いたビルドだけ) は、最初の画面を出さない
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // 単体テストはアプリの中で動き、アプリは最初の画面も出す (Xcode のテストのホストの仕組み)。最初の画面は写真ライブラリを読み、評価も断られた記録も無い候補が残るかを決めるために写真の中身を見るため、
            // 写真ライブラリを使うテスト (PhotoKitLibraryTests) と写真の読み出しと Vision を取り合わないよう、テストの時は出さない。
            // XCTestConfigurationFilePath: Xcode がテストを動かすプロセスに渡す環境変数
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                Color.clear
            } else {
                RootView()
            }
            #else
            RootView()
            #endif
        }
    }
}
