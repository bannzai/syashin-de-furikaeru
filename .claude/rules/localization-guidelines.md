---
paths:
  - "SyashinDeFurikaeru/**/*.swift"
  - "**/Localizable.xcstrings"
  - "**/InfoPlist.xcstrings"
---

# ローカライゼーションガイドライン

## 基本ルール

- アプリの基本言語は**英語**。`Text()` などの SwiftUI 標準のローカライズ対象や `String(localized:)` の文字列は**英文**で書く (英語圏のユーザーにはそのまま表示される)
- コード上のコメントは**日本語**
- 翻訳は String Catalog で管理する。画面の文言は `SyashinDeFurikaeru/Localizable.xcstrings`、ホーム画面の名前と許可を求める文言 (Info.plist のキー) は `SyashinDeFurikaeru/InfoPlist.xcstrings` に置く。コーディング段階での編集は、コードで追加した英語文言の **ja エントリーの追加に限る**。他言語のエントリーの追加・既存訳の変更は指示がある時だけ行う (他言語は `/translate-app-xcstrings` skill が英語原文と日本語訳を元に一括で翻訳する。プロジェクト固有の翻訳スクリプトは作らない)
- PCC に渡す指示文 (`RecapTuning.commentInstructions`) と PCC が返した賞の名前・講評は翻訳の対象にしない。講評を書かせる言語は指示文の中で指定する。今の既定の指示文は日本語に固定していて、端末の言語に合わせるのは英語の文言を足す作業で行う

## `// ja:` コメント

- アプリの UI 翻訳が必要な箇所 (`Text()` や `String(localized:)`) の直上に `// ja:` で日本語訳を書く。enum のケースやプロパティの説明コメントなど翻訳対象でないものには付けない
- 訳文中の改行は `\n` ではなく、コメントの空行として残す

## 固有名詞と機能名の扱い

- アプリ内の固有名詞・機能名が文中に出てくる場合は、直接文字列に含めず `Text()` の補間で埋め込む (固有名詞も多言語対応の対象で、String Catalog で一元管理するため)
- 固有名詞は引用符で囲む。英語はシングルクォート (`''`)、日本語は (`「」`)
