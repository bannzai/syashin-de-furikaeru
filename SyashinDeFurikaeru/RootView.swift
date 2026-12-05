import SwiftUI

/// アプリを開いた時に出る画面。今は何をするアプリかの説明だけを出す (始めるボタンとハイライトの画面は、後の変更で足す)。
/// 開発者メニューの入ったビルド (hasDeveloperMenu) では、右上から開発者メニューを開ける
struct RootView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // ja: 写真で振り返る
                Text("Photo Recap")
                    .font(.largeTitle.bold())
                // ja: 今年の写真から AI がハイライトを選び
                //
                // 選んだ理由の講評を添えます
                Text("AI picks highlights from this year's photos\nand tells you why each one made it")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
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
