import SwiftUI

/// 設定の画面。振り返りの音楽を切り替え、利用規約・プライバシーポリシー・問い合わせ先を開き、year の保存した評価と保存した顔の情報を消し、アプリの版を見せる。
/// 最初の画面 (RootView) から NavigationStack で開き、評価を消した後は最初の画面に戻る
struct SettingsView: View {
    /// 評価の保存先
    let store: YearEvaluationsStore
    /// 写真ごとの顔を調べた結果の保存先
    let photoFacesStore: PhotoFacesStore
    /// 評価を消す年 (振り返る年)
    let year: Int
    /// 振り返りで曲を流すか。この端末に保存し、振り返りの画面 (RecapPlayerView) が読む
    @AppStorage(recapMusicEnabledUserDefaultsKey) private var isMusicEnabled = recapMusicEnabledByDefault
    /// 評価を消す前の確かめの問いを出しているか
    @State private var isConfirmingDeletion = false
    /// 評価を消せなかった時のエラーの説明。消せなかったことを知らせていない時は nil
    @State private var deletionErrorDescription: String?
    /// 顔の情報を消す前の確かめの問いを出しているか
    @State private var isConfirmingFaceDeletion = false
    /// 顔の情報を消し終えたことを知らせているか
    @State private var isShowingFaceDeletionResult = false
    /// 顔の情報を消せなかった時のエラーの説明。消せなかったことを知らせていない時は nil
    @State private var faceDeletionErrorDescription: String?
    /// 評価を消した後に最初の画面へ戻る
    @Environment(\.dismiss) private var dismiss

    /// 音楽・規約・問い合わせ・保存した評価・保存した顔の情報・アプリの版の 6 つのまとまりを並べる
    var body: some View {
        Form {
            Section {
                // ja: 音楽
                Toggle("Music", isOn: $isMusicEnabled)
                    .accessibilityIdentifier("settings_music")
            } footer: {
                // ja: 振り返りでアップビートの曲を流します。消音モードの時は鳴りません
                Text("Plays an upbeat song during your recap. It stays silent when your iPhone is in Silent Mode")
            }
            Section {
                // ja: 利用規約
                Link("Terms of Service", destination: termsOfServiceURL)
                    .accessibilityIdentifier("settings_terms_of_service")
                // ja: プライバシーポリシー
                Link("Privacy Policy", destination: privacyPolicyURL)
                    .accessibilityIdentifier("settings_privacy_policy")
            }
            Section {
                // ja: メールで問い合わせる
                Link("Email us", destination: supportMailURL)
                    .accessibilityIdentifier("settings_email_us")
                // メールのアプリが無い端末でもアドレスを読んで写せるよう、長押しで写せる文字で出す
                Text(verbatim: supportEmailAddress)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("settings_support_email_address")
            } header: {
                // ja: お問い合わせ
                Text("Contact")
            }
            Section {
                // ja: 保存した評価を削除
                Button("Delete saved evaluations", role: .destructive) {
                    isConfirmingDeletion = true
                }
                .accessibilityIdentifier("settings_delete_saved_evaluations")
            } footer: {
                // ja: この iPhone に保存した %@ 年の評価 (賞の名前と講評・入れ替えた 12 選・1 年のひとこと) を消します
                Text("Deletes the awards and comments, your swapped top 12, and the year comment for \(String(year)) saved on this iPhone")
            }
            Section {
                // ja: 保存した顔の情報を削除
                Button("Delete saved face data", role: .destructive) {
                    isConfirmingFaceDeletion = true
                }
                .accessibilityIdentifier("settings_delete_saved_face_data")
                // ja: 保存した顔の情報を削除しますか
                .confirmationDialog("Delete saved face data?", isPresented: $isConfirmingFaceDeletion, titleVisibility: .visible) {
                    // ja: 削除
                    Button("Delete", role: .destructive) {
                        Task { await deleteSavedFaceData() }
                    }
                    .accessibilityIdentifier("settings_confirm_delete_saved_face_data")
                    // ja: キャンセル
                    Button("Cancel", role: .cancel) {}
                } message: {
                    // 戻った時に最初の画面が調べ直すのは、設定を開いた時に調べ終えていなかった時と、調べ終えた回に調べ損ねた写真か切り抜きの無い人があった時 (RecapPeopleScan.start)。
                    // それ以外は次にアプリを開いた時に調べ直すため、どちらの時かを分けずに書く
                    // ja: 戻った時か次にアプリを開いた時に、写真の顔をもう一度調べます
                    Text("Faces in your photos will be checked again when you go back or the next time you open the app")
                }
            } footer: {
                // ja: 一緒に写った人を見つけるために、この iPhone の中にだけ保存した顔の情報 (写真ごとの顔の位置と、顔を見分けるための数値) を消します。顔の情報は iPhone の外へ送らず、iCloud のバックアップにも入れていません
                Text("Deletes the face data saved only on this iPhone to find the people in your photos (where faces are in each photo and the numbers used to tell faces apart). Face data is never sent off your iPhone and is not included in iCloud backups")
            }
            Section {
                // ja: バージョン
                LabeledContent("Version") {
                    Text(verbatim: appVersionText(infoDictionary: Bundle.main.infoDictionary ?? [:]))
                }
                .accessibilityIdentifier("settings_app_version")
            }
        }
        // ja: 設定
        .navigationTitle("Settings")
        // ja: 保存した評価を削除しますか
        .confirmationDialog("Delete saved evaluations?", isPresented: $isConfirmingDeletion, titleVisibility: .visible) {
            // ja: 削除
            Button("Delete", role: .destructive) {
                Task { await deleteSavedEvaluations() }
            }
            .accessibilityIdentifier("settings_confirm_delete_saved_evaluations")
            // ja: キャンセル
            Button("Cancel", role: .cancel) {}
        } message: {
            // ja: 次に振り返りを見る時は写真をもう一度評価します
            Text("Your photos will be reviewed again next time you start a recap")
        }
        // ja: 保存した顔の情報を削除しました
        .alert("Deleted saved face data", isPresented: $isShowingFaceDeletionResult) {
            // ja: OK
            Button("OK", role: .cancel) {}
        }
        // ja: 顔の情報を削除できませんでした
        .alert("Couldn't delete face data", isPresented: Binding(get: { faceDeletionErrorDescription != nil }, set: { if !$0 { faceDeletionErrorDescription = nil } })) {
            // ja: OK
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: faceDeletionErrorDescription ?? "")
        }
        // ja: 評価を削除できませんでした
        .alert("Couldn't delete evaluations", isPresented: Binding(get: { deletionErrorDescription != nil }, set: { if !$0 { deletionErrorDescription = nil } })) {
            // ja: OK
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: deletionErrorDescription ?? "")
        }
    }

    /// 保存した顔の情報を消し、消し終えたことを知らせる。消せなかった時は理由を知らせる
    private func deleteSavedFaceData() async {
        if let errorDescription = await deleteSavedFaceDataReturningError(photoFacesStore: photoFacesStore) {
            faceDeletionErrorDescription = errorDescription
        } else {
            isShowingFaceDeletionResult = true
        }
    }

    /// year の保存した評価を消し、最初の画面に戻る。消せなかった時は戻らずに理由を知らせる
    private func deleteSavedEvaluations() async {
        if let errorDescription = await deleteSavedEvaluationsReturningError(store: store, year: year) {
            deletionErrorDescription = errorDescription
        } else {
            dismiss()
        }
    }
}

/// photoFacesStore の保存した顔の情報 (覚えた結果とファイル) を消す。
/// 消せた時 (消すファイルが無かった時を含む) は nil を、消せなかった時は利用者に見せる理由の説明を返す。設定の「保存した顔の情報を削除」が使う
func deleteSavedFaceDataReturningError(photoFacesStore: PhotoFacesStore) async -> String? {
    do {
        try await photoFacesStore.delete()
        return nil
    } catch {
        return error.localizedDescription
    }
}

/// store から year の保存した評価 (入れ替えた 12 選と 1 年のひとことを含む) を消す。
/// 消せた時 (消すものが無かった時を含む) は nil を、消せなかった時は利用者に見せる理由の説明を返す。設定の「保存した評価を削除」が使う
func deleteSavedEvaluationsReturningError(store: YearEvaluationsStore, year: Int) async -> String? {
    do {
        try await store.delete(year: year)
        return nil
    } catch {
        return error.localizedDescription
    }
}

/// Info.plist の値 infoDictionary から、アプリの版を「バージョン (ビルド番号)」の形で返す。値が無い項目は「?」にする
nonisolated func appVersionText(infoDictionary: [String: Any]) -> String {
    // ?: 値が無いことを、版の数字と見間違えない形で出す (ビルドの設定が欠けた時だけ起きる)
    "\(infoDictionary["CFBundleShortVersionString"] as? String ?? "?") (\(infoDictionary["CFBundleVersion"] as? String ?? "?"))"
}

#Preview {
    NavigationStack {
        SettingsView(store: .applicationSupport(), photoFacesStore: PhotoFacesStore(fileURL: nil), year: 2026)
    }
}
