# 写真と写真から得た情報を Apple より外に出さない

owner の原則 (`documents/DIRECTION.md`「決めたこと」2026-12-10: 「大事なのはAppleよりも外に出ないことだから」。決定: `documents/adr/0004-keep-photo-data-within-apple.md`)。守るのは「写真と、写真から得た情報が、Apple より外へ出ないこと」で、どの AI・処理を使うかは、この原則を満たす範囲で選ぶ。

## ルール

- 写真と、写真から得た情報 (顔の検出の結果と顔の数値・丸めていない座標・PCC が返した評価・写真ライブラリの識別子) を、Apple 以外のサーバー・SDK (計測・クラッシュ収集・広告の SDK、Apple 以外の AI の API、提供者のサーバー) へ送らない。Apple 以外へは何も送らない
- 端末の中の処理は使ってよい。Vision・Core ML・アプリに同梱したモデル (`assets/CREDITS.md` に出どころとライセンスを書く) で写真の中身を読んでよい
- 端末の外へ出してよい先は、Apple が運用する次の 2 つだけにする
  - 写真の中身を端末の外で読ませる先: Apple の Private Cloud Compute (Foundation Models の `PrivateCloudComputeLanguageModel`)
  - 写真の位置: 約 1 km に丸めた座標を、地名に変えるために Apple の地図のサービス (MapKit) へ。丸めていない座標は送らない
- 利用者が共有シートで選んだ先へ振り返りのページの画像を渡すのは、アプリが送ることに当たらない (送る先を決めるのは利用者で、利用者の操作でだけ起きる)。アプリが自分から送る先は上の 2 つだけにし、共有に渡した画像のファイルは共有シートを閉じたら消す
- PCC を使えない端末・上限に達した時・通信できない時は、Apple 以外の AI に切り替えず、理由を伝える画面を出す
- 端末の外へ送るもの・送る先を足す・変える時は、プライバシーポリシー (`docs/PrivacyPolicy-ja.md`)・App Privacy の回答 (`fastlane/app_privacy_details.json` と `documents/app-privacy.md`)・写真の許可を求める文言・最初の画面の写真の扱いの説明を同じ変更で見直す
