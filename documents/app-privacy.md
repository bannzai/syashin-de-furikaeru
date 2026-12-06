# App Privacy (App Store の「App のプライバシー」) の回答と根拠

回答の定義は `fastlane/app_privacy_details.json` が正。App Store Connect への適用は審査への提出の時に appstore-app-privacy skill で行う。

## 回答: データを収集しない (`DATA_NOT_COLLECTED`)

アプリが端末の外へ送るのは、評価のために Apple の Private Cloud Compute (PCC) へ送る、候補の写真を縮小した画像と指示の文だけ。提供者のサーバーは無く、計測・広告・クラッシュ収集の SDK も入れていない (`documents/adr/0002-evaluate-photos-only-with-private-cloud-compute-and-keep-no-backend.md`)。

PCC への送信を「収集」に数えない根拠 (どちらも 2026-12-05 に確認):

- Apple の「収集」の定義 ( https://developer.apple.com/app-store/app-privacy-details/ ): 「"Collect" refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time.」。同じページは「if data is sent to your servers then immediately discarded after servicing the request, you do not need to disclose this in your answers in App Store Connect.」とも書いている
- PCC での取扱いについての Apple の説明 ( https://security.apple.com/blog/private-cloud-compute/ ): 「PCC deletes the user's data after fulfilling the request, and no user data is retained in any form after the response is returned.」「personal user data sent to PCC isn't accessible to anyone other than the user — not even to Apple.」
- 提供者は PCC へ送った画像と PCC が返した評価を受け取るサーバーを持たない (評価は端末内のファイルにだけ保存する)

未確認のこと:

- 上の App Privacy のページは、PCC や Apple が運用するサービスへの送信を名指しして扱っていない。「収集しない」は上の 2 つの文からの提供者の読みで、Apple が開発者のアプリの PCC の利用をこう数えると明記した文は見つけていない
- PCC の説明は Apple Intelligence の要求についてのもので、開発者のアプリからの要求に限った説明は確認できていない

端末の外へ送るものを足した時 (計測の SDK・自前のサーバー・PCC 以外の AI) は、この回答とプライバシーポリシー (`docs/PrivacyPolicy-ja.md`) を同じ変更で見直す。
