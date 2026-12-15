# App Store の審査に出す手順

「写真で振り返る」を App Store の審査に出すまでの手順。コマンドはリポジトリのルートで実行する。

## 前提

- fastlane 2.240.1 以降
- App Store Connect API key の環境変数 `ASC_API_KEY_ID`・`ASC_API_KEY_ISSUER_ID`・`ASC_API_KEY_P8_BASE64`
- 審査へ提出する lane `submit_for_review` は、release-app skill (bannzai/castle) の雛形 `~/.agents/skills/release-app/templates/submit_for_review/Fastfile` を `fastlane/Fastfile` が読み込んで使う。雛形の無いマシンでは lane が出ない
- 審査の連絡先 (氏名・電話番号・メール) は、`submit_for_review` が環境変数 `RELEASE_APP_REVIEW_FIRST_NAME`・`RELEASE_APP_REVIEW_LAST_NAME`・`RELEASE_APP_REVIEW_PHONE_NUMBER`・`RELEASE_APP_REVIEW_EMAIL_ADDRESS` から、App Store Connect に空の項目だけを入れる。電話番号は `+` と国番号から書く (例: `+81 90 ...`)。`0` から始まる形は App Store Connect が「The phone number must be in a valid format」で拒む (2026-12-16 に実測)。値はリポジトリ・ログ・issue に書かない

## 1. ストアの情報を上げる

```sh
fastlane upload_store_info
```

Xcode のプロジェクトの `MARKETING_VERSION` の版に、次を入れる。審査には提出しない。何度実行しても同じ状態になり、変えたい時はリポジトリのファイルを直して実行し直す。

| 入れるもの | 正のファイル |
| --- | --- |
| 名前・副題・説明文・キーワード・宣伝文・サポートとプライバシーポリシーと紹介ページの URL・著作権 | `fastlane/metadata/<言語>/*.txt`・`fastlane/metadata/copyright.txt` |
| スクリーンショット (言語ごと。足し・消しは差分だけ) | `fastlane/screenshots/<言語>/` |
| 第 1 カテゴリ | `fastlane/Fastfile` の `primary_category` |
| 年齢制限の回答 | `fastlane/age_rating.json` (キーは App Store Connect API の `ageRatingDeclarations` の属性名) |
| コンテンツの権利の申告・価格 (無料)・配信する国と地域 | `fastlane/lib/store_info.rb` |
| 審査の担当者へのメモ (英語) | `fastlane/metadata/review_information/notes.txt` (連絡先のファイルは置かない) |

- 配信する国と地域は、最初の 1 回だけ作る (App Store Connect が 1 つのアプリに 1 度しか作らせないため)。後から変える時は App Store Connect の「価格および配信状況」で変える
- 審査の情報が既にあり審査の連絡先が空の時は、App Store Connect がメモだけの更新を拒むため、lane はメモを書かずに知らせる (「審査の連絡先が空のため書けません」)。`submit_for_review` は連絡先を入れてそのまま提出するため、その後に実行し直しても提出した版のメモは古いままになる。この知らせが出た時は、提出の前に App Store Connect の版の「App Review に関する情報」で連絡先を入れ、この lane を実行し直して「審査の担当者へのメモ: 書き直しました」が出てから提出する

## 2. 審査用のビルドを作る

```sh
gh workflow run ios-deploy.yml --ref main
```

開発者メニューを入れない (`-f developer_menu=true` を付けない)。配布の workflow は同時に 1 本しか動かせないので、動いている run が無いことを `gh run list --workflow ios-deploy.yml` で確かめてから起動する。ビルドは `MARKETING_VERSION` の版のビルドとして App Store Connect に上がる。App Store Connect の版の番号は `upload_store_info` が `MARKETING_VERSION` にそろえる (2026-12-16 に `1.0` を `1.0.0` にした)。

## 3. 提出の試し実行

```sh
fastlane submit_for_review version:<MARKETING_VERSION> build_number:<ビルド番号> dry_run:true
```

版の状態・ビルドの状態・審査の連絡先の未設定の項目・審査中の提出の有無を表示する。提出はしない。

## 4. 審査に提出する

owner の承認を取ってから実行する。直前の `fastlane upload_store_info` が「審査の担当者へのメモ: 審査の連絡先が空のため書けません」を出していた時は、メモが古いまま提出されるため、先に 1. の連絡先の手順を済ませる。

```sh
fastlane submit_for_review version:<MARKETING_VERSION> build_number:<ビルド番号>
```

## API で入れられない項目

- App Privacy の回答 (`fastlane/app_privacy_details.json`): App Store Connect API key では書けず、Apple ID のログインの記録が要る。appstore-app-privacy skill (`~/.agents/skills/appstore-app-privacy/SKILL.md`) の `privacy_apply.sh` で入れる (2026-12-16 に「データを収集しない」を登録して公開済み)
