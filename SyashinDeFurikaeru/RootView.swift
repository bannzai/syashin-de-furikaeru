import Photos
import SwiftUI

/// アプリを開いた時に出る画面。アプリの名前と、振り返りを開くボタンを出す (説明の文と、写真が PCC へ送られることの表示は、後の変更で足す)。
/// 開発者メニューの入ったビルド (hasDeveloperMenu) では、右上から開発者メニューを開ける
struct RootView: View {
    /// 開いている振り返りのページの並び。振り返りを開いていない時は nil
    @State private var recapPages: [any RecapPage]?
    /// 写真の許可を求めているか、写真を読み出しているか
    @State private var isLoadingRecap = false
    /// 写真へのアクセスが許可されず振り返りを作れないことを知らせているか
    @State private var isShowingPhotoAccessDenied = false
    /// 設定アプリを開く
    @Environment(\.openURL) private var openURL

    /// アプリの名前と、振り返りを開くボタンを画面の中央に出す
    var body: some View {
        NavigationStack {
            // 24: 題名と「振り返りを見る」のボタンを別のまとまりに見せる間隔の見当
            VStack(spacing: 24) {
                // ja: 写真で振り返る
                Text("Photo Recap")
                    .font(.largeTitle.bold())
                Button {
                    Task { await openRecap() }
                } label: {
                    if isLoadingRecap {
                        ProgressView()
                    } else {
                        // ja: 振り返りを見る
                        Text("Start recap")
                    }
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle)
                .controlSize(.large)
                .disabled(isLoadingRecap)
                .accessibilityIdentifier("open_recap")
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
            // ja: 写真へのアクセスが許可されていません
            .alert("Photo access is off", isPresented: $isShowingPhotoAccessDenied) {
                // ja: 設定を開く
                Button("Open Settings") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settingsURL)
                    }
                }
                // ja: キャンセル
                Button("Cancel", role: .cancel) {}
            } message: {
                // ja: 振り返りを作るには設定アプリで写真へのアクセスを許可してください
                Text("Allow photo access in Settings to make your recap")
            }
            .fullScreenCover(isPresented: Binding(get: { recapPages != nil }, set: { if !$0 { recapPages = nil } })) {
                if let recapPages {
                    RecapPlayerView(pages: recapPages, tuning: currentRecapTuning(), onClose: { self.recapPages = nil })
                }
            }
        }
    }

    /// 写真へのアクセスの許可を求め、許可されたら今年の写真から振り返りを作って開く。許可されない時は理由を知らせる
    private func openRecap() async {
        isLoadingRecap = true
        defer { isLoadingRecap = false }
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard let pages = await loadRecapPages(library: PhotoKitLibrary(), year: recapCalendar.component(.year, from: .now), calendar: recapCalendar) else {
            isShowingPhotoAccessDenied = true
            return
        }
        recapPages = pages
    }
}

#Preview {
    RootView()
}
