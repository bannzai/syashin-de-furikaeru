# 写真の中身を評価する呼び出し先は PCC だけにする

owner の決定 (`documents/DIRECTION.md`「決めたこと」2026-12-05: 「AIはPCCオンリー」) により、写真の中身を見て評価・講評する処理の呼び出し先は Apple の Private Cloud Compute (Foundation Models の `PrivateCloudComputeLanguageModel`) だけにする。

## ルール

- 端末内のモデル (Foundation Models の `SystemLanguageModel`)、Vision・Core ML による写真の中身の採点、Apple 以外の外部のサービス (HTTP の API) を、写真の評価・講評・候補の絞り込みに使わない
- 候補の絞り込みは、写真ライブラリが返す情報 (撮影日時・お気に入りの印・種類) だけで行い、画像の中身を読まない
- 例外は 2 つだけ (owner の決定 2026-12-06。`documents/adr/0003-wrapped-story-with-on-device-face-grouping-and-apple-geocoding.md`): 人のページのための、端末内の Vision による顔の検出と似た顔の束ね (写真の評価・講評・候補の絞り込みには使わない)。場所のページのための、約 1 km に丸めた座標の Apple の地図のサービスへの送信 (地名に変えるためだけ)
- PCC を使えない端末・上限に達した時・通信できない時は、ほかの AI に切り替えず、理由を伝える画面を出す
- 写真・評価・識別子・顔の情報・丸めていない座標を、PCC 以外の端末の外へ送る処理 (計測・クラッシュ収集の SDK を含む) を足さない。足す必要が出た時は、プライバシーポリシー (`docs/`)・App Privacy の回答 (`fastlane/app_privacy_details.json`)・写真の許可を求める文言を同じ変更で見直す
