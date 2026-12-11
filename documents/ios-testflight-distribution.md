# TestFlight への配布

GitHub Actions の workflow (`.github/workflows/ios-deploy.yml`) が、Release 構成のビルドを App Store Connect に上げ、TestFlight の内部テストに配る。生成と設計は ios-deploy-actions skill (bannzai/castle) に従う。

## 起動

main への push では起動しない (並行する作業者の PR が 1 日に何本も main に入り、そのたびに配布すると macOS の runner をテストと取り合うため)。配布する時に手で起動する。environment `ios-deploy` が配布できるブランチを main だけに絞っているため、`--ref` は main にする。

```sh
# 実機での確認用 (開発者メニューを入れる。PCC の実測はこちらで行う)
gh workflow run ios-deploy.yml --ref main -f developer_menu=true
# 審査に出せる形 (開発者メニュー無し)
gh workflow run ios-deploy.yml --ref main
```

完走の確認:

```sh
RUN_ID="$(gh run list --workflow ios-deploy.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
gh run watch "$RUN_ID" --exit-status
```

配布は同時に 1 本だけで、先に起動した実行が終わっていないと、最初の step (Reject concurrent dispatch) で失敗する。

## 開発者メニュー

開発者メニューは `#if DEBUG` のコードで、Release 構成には入らない。`developer_menu=true` で起動した時だけ、Release 構成のまま DEBUG の条件を足してコンパイルする。審査に出すビルドは、入力を指定せずに起動したものを使う。

## ビルド番号

ビルド番号 (`CURRENT_PROJECT_VERSION`) は `github.run_number + BUILD_NUMBER_OFFSET`。offset は 0 (2026-12-06 の時点で App Store Connect に上げたビルドが無く、最初の実行から番号が増えていけば足りるため)。

Upload to TestFlight まで進んで失敗した実行は Re-run しない (Re-run では run_number が変わらず、上げ済みと同じビルド番号の再送になって拒否される)。原因を直して新しく起動する。Upload より前の step で失敗した実行は、その番号がまだ上がっていないので Re-run してよい。

## 署名

- App ID: `com.bannzai.syashin-de-furikaeru`。Private Cloud Compute の Capability を有効にしてある (2026-12-06。App Store Connect API では拒否されるため、Apple ID でログインした状態から有効にした)
- entitlements に capability を足す時の手順: App ID でその Capability を有効にする → provisioning profile を `Config/SyashinDeFurikaeru.entitlements` を渡して発行し直す (下のコマンド) → Secret `IOS_PROVISIONING_PROFILE_BASE64` を更新する → 配布を起動する。2026-12-06 の Private Cloud Compute の有効化の時に、profile の発行と Secret の更新をいつどの順で行ったかの記録は無い
- 署名の結果: 2026-12-10 の配布 (https://github.com/bannzai/syashin-de-furikaeru/actions/runs/48645950471 ) のログで、アーカイブの entitlements に `com.apple.developer.private-cloud-compute` = 1 が入り、この profile で `ARCHIVE SUCCEEDED`・`EXPORT SUCCEEDED`・`UPLOAD SUCCEEDED` まで通った。PR の CI (`ci-test.yml`) は署名しない (`CODE_SIGNING_ALLOWED=NO`) ため、署名が通るかはこの配布でだけ確かめられる
- App Store Connect のアプリの ID: 6843627604
- 配布証明書: チームで使い回している Apple Distribution の証明書 (id 68L9PY6PX2)
- provisioning profile: `SyashinDeFurikaeru.AppStore`。この名前を、`project.pbxproj` のアプリ本体の Release の設定 `PROVISIONING_PROFILE_SPECIFIER[sdk=iphoneos*]` と、workflow の ExportOptions の両方に書いてある。名前を変える時は両方を揃える
- 手動署名にしているのは Release かつ実機の SDK だけ。Debug と simulator は自動署名のまま

App Extension は無い。足した時は、Extension の profile も発行し、workflow の profile の対応と Secrets を足す。profile を発行し直す時は、アプリ本体と Extension の全部を発行し直し、対応する Secrets を全部更新する (今は次の 1 つ):

```sh
bash ~/.claude/skills/ios-deploy-actions/scripts/signing-assets.sh create-profile \
  --name "SyashinDeFurikaeru.AppStore" --bundle-id com.bannzai.syashin-de-furikaeru \
  --certificate-id 68L9PY6PX2 --out ./tmp/signing \
  --entitlements Config/SyashinDeFurikaeru.entitlements --recreate
```

## Secrets

配布の資格情報は、リポジトリの Secrets ではなく、environment `ios-deploy` の secrets に置く (main 以外のブランチに置いた workflow から読めないようにするため)。名前: `ASC_API_KEY_ID`・`ASC_API_KEY_ISSUER_ID`・`ASC_API_KEY_P8_BASE64`・`IOS_P12_CERTIFICATE_BASE64`・`IOS_P12_PASSWORD`・`IOS_PROVISIONING_PROFILE_BASE64`。値の原本は 1Password にある (provisioning profile は上のコマンドで発行したファイル)。
