import SwiftUI

/// アプリの入口。最初の画面 (RootView) を 1 つのウィンドウに出す
@main
struct SyashinDeFurikaeruApp: App {
    /// 最初の画面を出すウィンドウ
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
