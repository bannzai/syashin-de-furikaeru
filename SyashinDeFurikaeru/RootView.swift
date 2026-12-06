import SwiftUI

/// アプリを開いた時に出る画面。今はアプリの名前だけを出す (始めるボタンとハイライトの画面は、後の変更で足す)
struct RootView: View {
    /// アプリの名前を画面の中央に出す
    var body: some View {
        // ja: 写真で振り返る
        Text("Photo Recap")
            .font(.largeTitle.bold())
            .padding()
    }
}

#Preview {
    RootView()
}
