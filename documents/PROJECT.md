# 写真で振り返る: 要件

今年撮った写真を、枚数・月ごとの推移・行った場所・一緒に写った人・AI が選んだハイライトと講評の順に、数字と写真が大きく動くページの連なり (振り返り) で見せる iOS アプリ。主な使い方は、自分の 1 年を見返すこと。共有は任意で、見せたい時だけ画像や動画にでき (行った場所と一緒に写った人は、選んだ時だけ入る)、忘年会の場で画面を見せる使い方もその 1 つとして残る。ページの一覧は DIRECTION.md「必要な機能」。

判断の根拠 (仮説・判定基準・必要な機能・決めたこと・用語) は [DIRECTION.md](DIRECTION.md) が正で、この文書は作る物の説明を持つ。起票元は https://github.com/bannzai/IdeaMemo/issues/418 。

## 事前調査

需要・競合・実現性の評価は [evaluation/2026-12-05-report.md](evaluation/2026-12-05-report.md)。結論は「作る」で、owner が採用した。

## 構成

| 項目 | 決定 | 理由 |
| --- | --- | --- |
| 対象 | iOS 27 以降の iPhone。SwiftUI | PCC を呼ぶ Foundation Models の API が iOS 27 から |
| 写真と写真から得た情報の行き先 | Apple より外に出さない。端末の中の処理 (Vision・Core ML・同梱したモデル) は使ってよい | owner の原則 (ADR 0004) |
| 写真の評価 | Apple の Private Cloud Compute (PCC) | 端末の外で写真の中身を読ませる先は PCC だけ (ADR 0004)。Apple 以外の AI は使わない |
| 候補の絞り込み | 端末内。写真の日時・お気に入りの印・種類と、端末の中の Vision で写真の中身から求めた写りの点・似た写真かを使う (中身から求めた情報は保存せず端末の外へ送らない) | PCC が 1 回に受け取れる量と 1 日の上限のため |
| 保存 | 端末内のファイル 1 つ (写真ごとの評価の一覧と、利用者が入れ替えた 12 選、1 年のひとこと) | サーバーも DB も要らない。形は [design/data-structure/2026-12-05.html](design/data-structure/2026-12-05.html) と、足すプロパティを書いた [design/data-structure/2026-12-06.html](design/data-structure/2026-12-06.html) |
| サーバー・DB・認証 | 持たない | 利用者ごとのデータを端末の外に置かない |
| 計測・クラッシュ収集 | SDK を入れない | Apple 以外のサーバー・SDK へ何も送らないため (ADR 0004)。ダウンロード数は App Store Connect で見る |
| 人のページ | 端末内の Vision で顔と目鼻の位置を見つけ、同梱した顔の認識のモデル (SFace を Core ML に変換したもの) の数値で似た顔を束ねる | 写真アプリの「ピープル」は外部のアプリから読めず、Vision だけでは同じ人を見分ける数値を作れないため。写真と顔の情報は端末の外に出さない (ADR 0004) |
| 場所のページ | 写真の位置情報を約 1 km に丸め、Apple の地図のサービスで地名に変える | 端末内だけでは座標を地名に変えられないため (ADR 0004) |
| 動画と画像の共有 | ページの動きを、外から渡す経過の時間で描く | 同じ絵を画面にも動画のコマにも描けるようにするため |
| 課金 | 無い | owner の決定 |
| 配信先 | App Store。実機での確認は TestFlight の内部テスト | owner の決定 |
| 紹介ページ・法務ドキュメント | GitHub Pages (`docs/`) | |

構成の決定の記録は [adr/](adr/)。

## 処理の流れ

1. 写真ライブラリの許可を得る
2. 今年の写真の情報 (日時・お気に入りの印・種類) を読み、候補を絞る
3. 候補を 1 枚ずつ縮めて PCC に渡し、点数・賞の名前・講評を受け取って保存する
4. 評価を撮った月で分け、点数の高い順に月ごとのハイライトと 1 年の 12 選を作る
5. 12 選の賞の名前と講評の文を PCC に渡し、1 年のひとことを書かせる
6. 写真の枚数・月ごとの枚数・場所・人・ハイライトを、振り返りのページとして順に見せる

2〜6 の量 (候補の枚数・ハイライトの枚数・画像の大きさなど) は調整する値として外から渡す (DIRECTION.md「作りながら調整する値」)。写真の読み出しと PCC の呼び出しも外から渡せる形にし、simulator とテストでは見本に差し替える (simulator には今年の写真も PCC も無いため)。

## 最初に確かめること

実装より先に、PCC が忘年会の場で待てる速さと回数で写真を評価できるかを実機で測る。開発者メニューの「PCC の実測」で、今年の写真を PCC に渡し、通った回数・1 枚あたりの応答時間・上限に当たった時のエラーを記録して書き出す。結果は [measurements/](measurements/) に置く。

- 61 回以上 (月ごとに 5 枚 × 12 か月と、1 年のひとことの 1 回) を 1 枚 10 秒以内: 今の形で進める
- 13〜60 回: 月ごとに渡す枚数を減らす (3 枚なら 37 回)
- 61 回以上だが 1 枚 10 秒を超える: 渡す画像の長辺を下げて測り直し、それでも超える時は事前に結果を作っておく導線を前に出す
- 13 回未満: 起票元のセッションに結果を伝えて進め方を聞く (実装側がほかの AI に替えない)

## PCC を使う条件 (2026-12-05 に調べた範囲)

- 第三者のアプリから PCC のモデルへ画像を渡せる。出典: https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute
- 利用の条件は、App Store Small Business Program への加入、アプリの初回ダウンロード数が 200 万未満、利用資格 (entitlement) の割り当て。出典: https://developer.apple.com/private-cloud-compute/
- App ID で Private Cloud Compute の Capability を有効にする操作は、App Store Connect API では拒否された (2026-12-05 に `com.bannzai.syashin-de-furikaeru` で `POST /v1/bundleIdCapabilities` の `PRIVATE_CLOUD_COMPUTE` を試した)。Apple ID でログインした状態から有効にする (別のアプリで 2026-11-25 に通った方法)。この App ID でも 2026-12-06 にこの方法で有効にした。有効にした後の署名の手順と、PCC の entitlement 付きで署名したビルドを TestFlight に上げた記録は `documents/ios-testflight-distribution.md`「署名」にある
- Small Business Program への加入と利用資格の割り当てが済んでいるかは、このリポジトリでは確かめていない (署名が通ることは、PCC を呼べることを示さない)。実機で PCC を呼んで確かめる (「ユーザー作業の一覧」 https://github.com/bannzai/syashin-de-furikaeru/issues/2 の「実機で PCC の実測をする」)
- 1 日に呼べる回数には上限があり、数は公開されていない (同じページの脚注: 「Daily limits may vary by feature, request complexity, system demand, system policies, and other factors. Expanded access to such features will be available for a fee in the future.」)
- 開発者側の費用は、同じページが「with no cloud API cost」と書いている (条件を満たす開発者について)
