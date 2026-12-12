import Foundation

/// GitHub Pages で日本語と英語の 2 つを配る規約の文書の URL。documentName は URL とファイル名の、言語の印 (-ja・-en) の前の部分 (docs/<documentName>-ja.md と docs/<documentName>-en.md)。
/// アプリの画面の言語 localization (Bundle の preferredLocalizations の先頭。例: ja・en) が日本語の時は日本語の文書、それ以外の時 (言語が分からない時を含む) は英語の文書を返す
nonisolated func legalDocumentURL(documentName: String, localization: String?) -> URL {
    // false: 言語が分からない時は、日本語を読めるか分からないため英語にする
    URL(string: "https://bannzai.github.io/syashin-de-furikaeru/\(documentName)-\((localization.map { Locale(identifier: $0).language.languageCode == .japanese } ?? false) ? "ja" : "en")")!
}

/// 利用規約のページ。アプリの画面の言語 (端末の言語の設定からアプリが選んだ言語) に合わせる。設定の画面が開く
nonisolated var termsOfServiceURL: URL {
    legalDocumentURL(documentName: "Terms", localization: Bundle.main.preferredLocalizations.first)
}

/// プライバシーポリシーのページ。アプリの画面の言語 (端末の言語の設定からアプリが選んだ言語) に合わせる。最初の画面と設定の画面が開く
nonisolated var privacyPolicyURL: URL {
    legalDocumentURL(documentName: "PrivacyPolicy", localization: Bundle.main.preferredLocalizations.first)
}

/// 問い合わせ先のメールアドレス。紹介ページ (docs/_layouts/landing.html) の問い合わせ先に公開しているものと同じ
nonisolated let supportEmailAddress = "bannzai.app@gmail.com"

/// 問い合わせ先へメールを書く画面を開く URL
nonisolated let supportMailURL = URL(string: "mailto:\(supportEmailAddress)")!
