import SwiftUI

/// アプリを開いた時に出る画面。アプリの名前と、振り返りを開くボタンを出す (説明の文と、写真が PCC へ送られることの表示は、後の変更で足す)。
/// 開発者メニューの入ったビルド (hasDeveloperMenu) では、右上から開発者メニューを開ける
struct RootView: View {
    /// 開発者メニューで変えて保存した調整する値 (JSON)。値は currentRecapTuning() が読む。ここに置くのは、開発者メニューで値を変えて戻った時に、この画面を描き直させて新しい値を渡すため
    @AppStorage(savedRecapTuningUserDefaultsKey) private var savedRecapTuning: Data?

    /// アプリの名前と、振り返りを始める画面の中身を画面の中央に出す
    var body: some View {
        NavigationStack {
            // 24: 題名と「振り返りを見る」のボタンを別のまとまりに見せる間隔の見当
            VStack(spacing: 24) {
                // ja: 写真で振り返る
                Text("Photo Recap")
                    .font(.largeTitle.bold())
                RecapHomeView(sources: .live, year: recapCalendar.component(.year, from: .now), tuning: currentRecapTuning())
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
