import SwiftUI

/// アプリの入口。最初の画面 (RootView) を 1 つのウィンドウに出す
@main
struct SyashinDeFurikaeruApp: App {
    /// 画面を出す前に、同梱した書体を名前で引けるようにし、前に共有シートを開いたまま終わった時のページの画像を消す
    init() {
        registerRecapFonts()
        removeLeftoverSharedRecapPageImages(directory: .temporaryDirectory)
    }

    /// 最初の画面を出すウィンドウ
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
