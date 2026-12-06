import Foundation

/// 利用規約のページ (docs/Terms-ja.md を GitHub Pages で配る URL)。設定の画面が開く
nonisolated let termsOfServiceURL = URL(string: "https://bannzai.github.io/syashin-de-furikaeru/Terms-ja")!

/// プライバシーポリシーのページ (docs/PrivacyPolicy-ja.md を GitHub Pages で配る URL)。最初の画面と設定の画面が開く
nonisolated let privacyPolicyURL = URL(string: "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-ja")!

/// 問い合わせ先のメールアドレス。docs/index.md の「サポート・お問い合わせ」に公開しているものと同じ
nonisolated let supportEmailAddress = "bannzai.app@gmail.com"

/// 問い合わせ先へメールを書く画面を開く URL
nonisolated let supportMailURL = URL(string: "mailto:\(supportEmailAddress)")!
