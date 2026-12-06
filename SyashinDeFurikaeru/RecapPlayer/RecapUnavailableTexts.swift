import SwiftUI

/// PCC を使えない理由 reason を利用者に伝える、理由の文 (reason) と、利用者が次にすることの文 (nextStep) を返す。
/// 理由のページ (RecapUnavailablePage) がこの 2 つを出す。Private Cloud Compute と Apple Intelligence の名前は固有名詞として補間で埋め込む (.claude/rules/localization-guidelines.md)
nonisolated func recapUnavailableTexts(reason: RecapUnavailableReason) -> (reason: String, nextStep: String) {
    // ja: Private Cloud Compute
    let privateCloudComputeName = String(localized: "Private Cloud Compute")
    // ja: Apple Intelligence
    let appleIntelligenceName = String(localized: "Apple Intelligence")
    switch reason {
    case .deviceNotEligible:
        return (
            // ja: この iPhone では「%@」を使えません
            String(localized: "This iPhone can't use '\(privateCloudComputeName)'"),
            // ja: AI のハイライトは「%@」に対応した iPhone で見られます
            String(localized: "See AI highlights on an iPhone that supports '\(appleIntelligenceName)'")
        )
    case .systemNotReady:
        return (
            // ja: 「%@」の準備ができていません
            String(localized: "'\(privateCloudComputeName)' isn't ready"),
            // ja: 設定で「%@」をオンにしてもう一度試してください
            String(localized: "Turn on '\(appleIntelligenceName)' in Settings and try again")
        )
    case .quotaLimitReached(let resetDate):
        return (
            // ja: 「%@」を使える上限に達しました
            String(localized: "You've reached the limit for '\(privateCloudComputeName)'"),
            resetDate.map {
                // ja: %@ 以降にもう一度試してください
                String(localized: "Try again after \($0.formatted(date: .abbreviated, time: .shortened))")
            }
                // ja: 時間をおいてもう一度試してください
                ?? String(localized: "Wait a while and try again")
        )
    case .networkFailure:
        return (
            // ja: 「%@」につながりませんでした
            String(localized: "Couldn't connect to '\(privateCloudComputeName)'"),
            // ja: 通信を確かめてもう一度試してください
            String(localized: "Check your connection and try again")
        )
    case .serviceUnavailable:
        return (
            // ja: 「%@」を今は使えません
            String(localized: "'\(privateCloudComputeName)' isn't available right now"),
            // ja: 時間をおいてもう一度試してください
            String(localized: "Wait a while and try again")
        )
    }
}

/// 写真へのアクセスが許可されず振り返りを作れないことを伝える、理由の文 (reason) と、利用者が次にすることの文 (nextStep) を返す。
/// photoAccessDeniedAlert がこの 2 つを出す
nonisolated func photoAccessDeniedTexts() -> (reason: String, nextStep: String) {
    (
        // ja: 写真へのアクセスが許可されていません
        String(localized: "Photo access is off"),
        // ja: 振り返りを作るには設定アプリで写真へのアクセスを許可してください
        String(localized: "Allow photo access in Settings to make your recap")
    )
}

extension View {
    /// isPresented が true の間、写真へのアクセスが許可されていないことを伝え、設定アプリを開くボタンを出すアラートを重ねる。
    /// 最初の画面と開発者メニューの両方がこれを使う
    func photoAccessDeniedAlert(isPresented: Binding<Bool>) -> some View {
        modifier(PhotoAccessDeniedAlert(isPresented: isPresented))
    }
}

/// photoAccessDeniedAlert の中身。設定アプリを開く openURL を環境から読むため ViewModifier にしている
private struct PhotoAccessDeniedAlert: ViewModifier {
    /// アラートを出しているか
    @Binding var isPresented: Bool
    /// 設定アプリを開く
    @Environment(\.openURL) private var openURL

    /// content に、理由の文を題名に、次にすることの文を本文にしたアラートを重ねる
    func body(content: Content) -> some View {
        let texts = photoAccessDeniedTexts()
        return content.alert(texts.reason, isPresented: $isPresented) {
            // ja: 設定を開く
            Button("Open Settings") {
                if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    openURL(settingsURL)
                }
            }
            .accessibilityIdentifier("photo_access_open_settings")
            // ja: キャンセル
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(texts.nextStep)
        }
    }
}
