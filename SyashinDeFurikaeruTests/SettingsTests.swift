import Foundation
import Testing

@testable import SyashinDeFurikaeru

/// 設定と最初の画面が使うリンク (AppLinks.swift) と、設定に出すアプリの版 (appVersionText) のテスト
struct SettingsTests {
    /// 問い合わせ先は、紹介ページ (docs/_layouts/landing.html) に書いた公開のアドレスを指す
    @Test func supportLinkPointsToPublishedAddress() {
        #expect(supportMailURL.absoluteString == "mailto:bannzai.app@gmail.com")
    }

    /// 画面の言語が日本語 (地域つきを含む) の時は、日本語の利用規約・プライバシーポリシー (docs/*-ja.md の公開の URL) を開く
    @Test(arguments: ["ja", "ja-JP", "ja_JP"])
    func japaneseLocalizationOpensJapaneseDocuments(localization: String) {
        #expect(legalDocumentURL(documentName: "Terms", localization: localization).absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/Terms-ja")
        #expect(legalDocumentURL(documentName: "PrivacyPolicy", localization: localization).absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-ja")
    }

    /// 画面の言語が日本語でない時 (英語・アプリが訳していない言語・言語が分からない時) は、英語の利用規約・プライバシーポリシー (docs/*-en.md の公開の URL) を開く
    @Test(arguments: ["en", "en-GB", "fr", "zh-Hans", "", nil] as [String?])
    func otherLocalizationsOpenEnglishDocuments(localization: String?) {
        #expect(legalDocumentURL(documentName: "Terms", localization: localization).absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/Terms-en")
        #expect(legalDocumentURL(documentName: "PrivacyPolicy", localization: localization).absoluteString == "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-en")
    }

    /// 画面に出すリンクは、利用規約は利用規約の、プライバシーポリシーはプライバシーポリシーの公開の URL (日本語か英語のどちらか。どちらになるかはテストを動かす端末の言語で変わる) を指す
    @Test func appLinksPointToPublishedLegalDocuments() {
        #expect(
            [
                "https://bannzai.github.io/syashin-de-furikaeru/Terms-ja",
                "https://bannzai.github.io/syashin-de-furikaeru/Terms-en",
            ].contains(termsOfServiceURL.absoluteString)
        )
        #expect(
            [
                "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-ja",
                "https://bannzai.github.io/syashin-de-furikaeru/PrivacyPolicy-en",
            ].contains(privacyPolicyURL.absoluteString)
        )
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
