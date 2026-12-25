# 写真で振り返る

今年の写真から AI (Apple の Private Cloud Compute) が選んだハイライトを、講評つきで振り返る iOS アプリ (iOS 27 以降の iPhone)。

## 概要
@README.md

要件は `documents/PROJECT.md`、方向性 (仮説・判定基準・必要な機能・作りながら調整する値・決めたこと・用語) は `documents/DIRECTION.md`。issue を書く時と読む時は、プロダクト固有の言葉の意味を同文書の「用語」で確かめる。

## Apple より外へ情報を出さない

このアプリは、Apple 以外の相手 (開発者のサーバー・計測やクラッシュ収集の SDK・Apple 以外の AI の API・ログの送信先) へ、情報を何も送らない (owner の原則。決定: [ADR 0004](documents/adr/0004-keep-photo-data-within-apple.md))。開発者メニューと、開発者メニューを入れたビルド (TestFlight の内部テストのビルドを含む) も同じで、検証・計測・デバッグのためでも例外にしない。

- アプリが自分から端末の外へ送ってよい先と中身、端末の中で使ってよい処理は `.claude/rules/keep-photo-data-within-apple.md` が正
- 通信する処理・外部の SDK・Swift Package を足す変更は、送る先が Apple だけであることを PR の本文に書く。Apple 以外へ送る変更は、owner の決定 (ADR の置き換え) が無い限り入れない

## Xcode プロジェクト構成の変更

- `SyashinDeFurikaeru.xcodeproj` をプロジェクト構成の唯一の正とする。XcodeGen と `project.yml` は使わず、`xcodegen generate` を実行しない (理由: [ADR 0001](documents/adr/0001-manage-xcode-project-directly.md)。機械検査: `~/.agents/skills/create-new-app/scripts/check-setup.sh` の `xcode-project-source` 項目)
- ソースのディレクトリ (`SyashinDeFurikaeru/`・`SyashinDeFurikaeruTests/`) は Xcode の同期フォルダで、ファイルを足す・消すだけでターゲットに反映される。ターゲットに入れないファイル (entitlements 等) は `Config/` に置く
- ターゲット、Build Settings、Build Phases、Scheme、Swift Package の変更は Xcode の GUI で行う。自動化が必要な場合は、プロジェクト構成を `SyashinDeFurikaeru.xcodeproj/project.pbxproj`、Scheme を `SyashinDeFurikaeru.xcodeproj/xcshareddata/xcschemes/*.xcscheme` で直接編集する
- 変更後は `git diff -- SyashinDeFurikaeru.xcodeproj` で意図した差分だけであることを確認し、下の「検証方法」の入口で検証する

## App Store の審査に出す

ストアの情報を上げる・審査用のビルドを作る・審査に出す手順は `documents/app-store-submission.md`。

## 検証方法

ビルド・テスト・Simulator・ブラウザをどのマシンで動かすかは、このリポジトリでは決めず、ユーザー設定 (`~/.claude/CLAUDE.md` と、verify skill `~/.claude/skills/verify/SKILL.md` の「実行場所の判定」、ios-simulator skill `~/.claude/skills/ios-simulator/SKILL.md` の Phase 1) に従う。下は、このリポジトリに固有の入口だけを書く。

| 確かめること | 入口 | 補足 |
| --- | --- | --- |
| ビルドとユニットテスト | `make test` (CI と同じ引数の `xcodebuild test`) と GitHub Actions (`.github/workflows/ci-test.yml`) | `make test` の前に、使う simulator で写真の許可を与える (`xcrun simctl privacy <UDID> grant photos com.bannzai.syashin-de-furikaeru`。CI も同じ操作をしてからテストする。許可が無いと写真の読み出しのテストが失敗する)。GitHub Actions のテストは PR の push では起動しない (macOS の runner を 5 分以上使うため)。GitHub Actions で確かめる時は `gh workflow run ci-test.yml --ref <ブランチ>` で流す。マージの前には自動マージの検査が PR の head で起動して成功を確かめる。runner は `xcode-27` (iOS 27 の SDK と simulator がある GitHub-hosted runner はこれだけ) |
| 画面の見た目 (アプリの主要な画面と、紹介ページ・規約のページ) | GitHub Actions (`.github/workflows/snapshot-testing.yml`。撮った画像を `snapshot-tests/__Snapshots__/` の基準画像と比べる) | 紹介ページ・規約のページは PR の push ごとに比べる。アプリの画面は macOS の runner を 5 分以上使うため、PR の push では比べず、マージの前に自動マージの検査が PR の head で起動して成功を確かめる (先に確かめる時は `gh workflow run snapshot-testing.yml --ref <ブランチ>`)。見た目を意図して変えた PR では、artifact `snapshot-baselines` の画像を見て意図どおりと確かめてから `bash ~/.claude/skills/setup-snapshot-testing/scripts/update-baselines.sh` で取り込む。手元で撮った画像は基準にしない。画面を足した時は `SyashinDeFurikaeruTests/AppScreenSnapshotTests.swift`、ページを足した時は `snapshot-tests/landing.spec.ts` に足す |
| Swift の書式 | PR の CI (`.github/workflows/ci-lint.yml`。`swift format lint --strict --recursive .`) | 設定は `.swift-format` |
| スクリプトのテスト | PR の CI (`.github/workflows/ci-scripts.yml`) | |
| 画面の表示 (最初の画面・ハイライトの画面・使えない時の画面・設定・開発者メニュー) | iOS Simulator | 入口は下の「動作確認 (UI・挙動)」。ハイライトと評価は、開発者メニューの見本で出す (`.claude/rules/debug-menu-for-verification.md`) |
| 紹介ページ・利用規約・プライバシーポリシーのビルド | PR の CI (`.github/workflows/ci-docs.yml`。GitHub Pages と同じ Jekyll で `docs/` をビルドし、ストアに登録する URL が指すページができることを確かめる) | `docs/` を変えた PR で動く |
| 紹介ページ・利用規約・プライバシーポリシーの配信 | GitHub Pages (main の `/docs`) の URL `https://bannzai.github.io/syashin-de-furikaeru/`・`/en`・`/Terms-ja`・`/Terms-en`・`/PrivacyPolicy-ja`・`/PrivacyPolicy-en` を `curl -sI` で 200 か確かめ、表示は agent-browser か webtunnel で開いて見る | main に入るまで URL は 404 |
| 今年の写真の読み出し → 候補の絞り込み → PCC の評価 → ハイライトの表示の通しと、PCC の実測 | 実機 (iOS 27。Apple Intelligence に対応した iPhone)。「ユーザー作業の一覧」issue の「実機・実環境での確認」に書いて owner に頼む | 下の「simulator で確かめられないこと」のため。実機には TestFlight の内部テストで入れる (手順は `documents/ios-testflight-distribution.md`) |

- 動作確認 (UI・挙動): `/ios-simulator` skill を起点にし、simulator に触る前に `bash ~/.claude/skills/ios-simulator/scripts/decide-route.sh bannzai/syashin-de-furikaeru` を実行して、出力の `ROUTE=`・`NEXT=` に従う
  - simtunnel (GitHub Actions の macOS runner 上のリモート iOS Simulator) を使う時: 検証対象のブランチを push してから `SIMTUNNEL_REPO=bannzai/syashin-de-furikaeru ~/ghq/github.com/bannzai/simtunnel/local/simtunnel up <セッション名> --ref <ブランチ> --wait` で起動する (`--ref` を省略すると main がビルドされる)。caller workflow は `.github/workflows/simulator-session.yml`。セッション名は `syashin-de-furikaeru-<worktree 名>` (例: `syashin-de-furikaeru-issue-12`)。操作・スクリーンショットは `/ios-simulator` skill の `scripts/ios-wda.sh --session <セッション名>` か、`.mcp.json` に書き込んだ mobile-mcp 互換ツールで行う。確認が終わったら `SIMTUNNEL_REPO=bannzai/syashin-de-furikaeru ~/ghq/github.com/bannzai/simtunnel/local/simtunnel down <セッション名>` で閉じる (macOS runner の並列上限を CI と共有するため放置しない)
  - 到達困難な状態 (今年の写真・PCC の評価・使えない状態) は開発者メニューで作る。リモートでは `xcrun simctl` を使えないため、必要な操作が無ければ開発者メニューに追加してから検証する。ロケールの切り替えのようにアプリ起動前に効かせる設定は、`ios-wda.sh launch` の `--arg` (例: `--arg -AppleLanguages --arg '(ja)'`) で起動引数として渡す
  - simtunnel で成立しない検証と、simtunnel を使えない事情は、`decide-route.sh` に `--reason <条件名>` で申告する (条件名の一覧は `decide-route.sh --help`)

simtunnel は、リポジトリの Secrets の `TS_OIDC_CLIENT_ID` と `TS_OIDC_AUDIENCE` で tailnet に参加する (`gh secret list` で確かめる)。

### simulator で確かめられないこと

- PCC の評価: GitHub-hosted runner の simulator では Foundation Models が使えない見込み。Apple の DTS の回答 (2025-06、macOS 26 の時点) は「An iOS simulator uses the models on macOS 26, and yet, Apple Intelligence currently isn't available on macOS running on a VM」( https://developer.apple.com/forums/thread/790860 ) で、GitHub-hosted runner は仮想マシンである。この 2 つからの推測で、macOS 27 の runner と PCC での実測はしていない
- 今年の写真: runner の simulator の写真ライブラリには、利用者が今年撮った写真が無い

そのため、写真の読み出しと PCC の呼び出しは外から渡せる形にし、それに依存しない部分 (候補の絞り込み・ハイライトの選び方・評価の保存と読み出し・画面の表示) を、見本を渡してユニットテストと simulator で確かめる。

### Makefile の入口

- `make` (既定 target の `ios`): simulator 向けにビルドし、sim-boot で起動したプロジェクト固有の simulator に入れて起動する
- `make install-device`: 実機向けにビルドして実機に入れる (`FASTLANE_TEAM_ID` か `DEVELOPMENT_TEAM=<Team ID>` が要る)
- ビルドのログは `./tmp/build.log` に保存し、全文を warning / error で検査する
