import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 設定と最初の画面が使うリンク (AppLinks.swift) と、設定に出すアプリの版 (appVersionText) のテスト
struct SettingsTests {
    /// 利用規約・プライバシーポリシー・問い合わせ先は、issue #31 と docs/index.md に書いた公開の URL とアドレスを指す
    @Test func linksPointToPublishedDocumentsAndSupportAddress() {
        #expect(termsOfServiceURL.absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/Terms-ja")
        #expect(privacyPolicyURL.absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-ja")
        #expect(supportMailURL.absoluteString == "mailto:bannzai.app@gmail.com")
    }

    /// 版はバージョンとビルド番号を「1.0 (3)」の形で出す
    @Test func versionTextShowsVersionAndBuildNumber() {
        #expect(appVersionText(infoDictionary: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "3"]) == "1.0 (3)")
    }

    /// 値が無い項目は「?」にする (空の辞書・片方だけある時)
    @Test func versionTextMarksMissingValues() {
        #expect(appVersionText(infoDictionary: [:]) == "? (?)")
        #expect(appVersionText(infoDictionary: ["CFBundleShortVersionString": "1.0"]) == "1.0 (?)")
    }
}
