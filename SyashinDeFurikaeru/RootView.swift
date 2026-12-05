import SwiftUI

/// アプリを開いた時に出る画面。今はアプリの名前だけを出す (始めるボタンとハイライトの画面は、後の変更で足す)。
/// 開発者メニューの入ったビルド (hasDeveloperMenu) では、右上から開発者メニューを開ける
struct RootView: View {
    /// アプリの名前を画面の中央に出す
    var body: some View {
        NavigationStack {
            // ja: 写真で振り返る
            Text("Photo Recap")
                .font(.largeTitle.bold())
                .padding()
                .toolbar {
                    if hasDeveloperMenu {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink {
                                DeveloperMenuView()
                            } label: {
                                // ja: 開発者メニュー
                                Label("Developer Menu", systemImage: "hammer")
                            }
                            .accessibilityIdentifier("debug_open_developer_menu")
                        }
                    }
                }
        }
    }
}

#Preview {
    RootView()
}
