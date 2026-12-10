import SwiftUI

/// アプリを開いた時に出る画面。アプリの名前・何をするアプリか・写真が PCC へ送られること・丸めた位置が Apple の地図のサービスへ送られることとプライバシーポリシーへのリンクを、振り返りを開くボタンより上に出す。
/// 左上から設定を、開発者メニューの入ったビルド (hasDeveloperMenu) では右上から開発者メニューを開ける。色と書体はモック (documents/design/mock-2026-12-06) のページ 1 に揃える
struct RootView: View {
    /// 開発者メニューで変えて保存した調整する値 (JSON)。値は currentRecapTuning() が読む。ここに置くのは、開発者メニューで値を変えて戻った時に、この画面を描き直させて新しい値を渡すため
    @AppStorage(savedRecapTuningUserDefaultsKey) private var savedRecapTuning: Data?

    /// 振り返る年。振り返りを始める画面と、設定で評価を消す年に同じ値を使う
    private let year = recapCalendar.component(.year, from: .now)

    /// 上から、題名・説明・写真の扱い・振り返りを始める画面の中身を並べる。小さい画面や大きな文字でも切れないようスクロールできる
    var body: some View {
        NavigationStack {
            ScrollView {
                // 24: 題名・説明・写真の扱い・ボタンを別のまとまりに見せる間隔の見当
                VStack(alignment: .leading, spacing: 24) {
                    // ja: 写真で振り返る
                    Text("Photo Recap")
                        // 44: モックのページ 1 の大きな日本語 (「枚」) と同じ大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: 44, relativeTo: .largeTitle))
                    // ja: 今年の写真を枚数・月ごとの推移・行った場所・一緒に写った人・AI が選んだハイライトと講評で振り返ります
                    Text("Look back on this year's photos through the photo count, monthly trends, places you went, people you were with, and highlights the AI picks with comments")
                        // 22: モックのページの見出し (26) より一段小さく、説明の数行が画面に収まる大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: 22, relativeTo: .title3))
                        .accessibilityIdentifier("home_app_description")
                    photoHandling
                    RecapHomeView(sources: .live, year: year, tuning: currentRecapTuning())
                        .frame(maxWidth: .infinity)
                }
                .padding(recapMockSideMargin)
            }
            .foregroundStyle(RecapColor.ink.color)
            .background(RecapColor.lime.color.ignoresSafeArea())
            .tint(RecapColor.ink.color)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView(store: RecapSources.live.store, year: year)
                    } label: {
                        // ja: 設定
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("open_settings")
                }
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

    /// 写真の扱いの説明 (候補に選んだ写真だけが PCC へ送られること・丸めた位置が Apple の地図のサービスへ送られること・顔は端末の中で見分けて送らないこと・開発者のサーバーが無いこと) と、プライバシーポリシーを開くリンク。
    /// 「振り返りを見る」を押す前に読めるよう、ボタンより上に置く (docs/PrivacyPolicy-ja.md「外国にある第三者への提供」が約束する表示)
    private var photoHandling: some View {
        // 8: 見出し・本文・リンクを 1 つのまとまりに見せる間隔の見当
        VStack(alignment: .leading, spacing: 8) {
            // ja: 写真の扱い
            Text("About your photos")
                // 16: 説明より一段小さい見出し
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
            // ja: AI に見せるために選んだ写真だけを Apple の「%@」へ送ります
            //
            // 地名を出すために約 1 km に丸めた写真の位置を Apple の地図のサービスへ送ります
            //
            // 一緒に写った人の顔はこの iPhone の中で見分け 見分けた結果はどこにも送りません
            //
            // 開発者のサーバーは無いため写真と評価が開発者に届くことはありません
            Text(
                "Only the photos picked for the AI are sent to Apple's '\(String(localized: "Private Cloud Compute"))'\nTo show place names, photo locations rounded to about 1 km are sent to Apple's map service\nFaces in your photos are found and grouped on this iPhone and what's found is never sent anywhere\nThere's no developer server so your photos and evaluations never reach the developer"
            )
            // 14: モックの講評の本文と同じ大きさ
            .font(RecapFont.zenKakuGothicNewMedium.font(size: 14, relativeTo: .body))
            .accessibilityIdentifier("home_photo_handling")
            // ja: プライバシーポリシー
            Link("Privacy Policy", destination: privacyPolicyURL)
                // 14: すぐ上の写真の扱いの本文と同じ大きさで、太字と下線でリンクと見分ける
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 14, relativeTo: .body))
                .underline()
                .accessibilityIdentifier("home_privacy_policy")
        }
    }
}

#Preview {
    RootView()
}
