# App Privacy (App Store の「App のプライバシー」) の回答と根拠

回答の定義は `fastlane/app_privacy_details.json` が正。App Store Connect への適用は審査への提出の時に appstore-app-privacy skill で行う。

## 回答: データを収集しない (`DATA_NOT_COLLECTED`)

アプリが端末の外へ送るのは 2 つ。評価のために Apple の Private Cloud Compute (PCC) へ送る、候補の写真を縮小した画像と指示の文・賞の名前と講評の文。場所のページのために Apple の地図のサービスへ送る、約 1 km に丸めた座標。候補を選ぶための写りの点と似た写真の見分け (Vision) と、人のページの顔の検出と似た顔の束ね (Vision とアプリに同梱した顔の認識のモデル) は端末内だけで行い、その結果と顔の情報を送らない。写真ごとに調べた顔の結果 (顔の数値と枠) は端末内の本アプリだけが読める領域に保存するが、端末の外へ送らず iCloud のバックアップにも入れない (`documents/adr/0005-store-face-results-on-device.md`)。端末内にだけ置くデータは、下の Apple の定義の「収集」(端末の外へ送ること) に当たらないため、この保存を足しても回答は変わらない。提供者のサーバーは無く、計測・広告・クラッシュ収集の SDK も入れていない (原則と決定: `documents/adr/0004-keep-photo-data-within-apple.md`)。

PCC への送信を「収集」に数えない根拠 (どちらも 2026-12-05 に確認):

- Apple の「収集」の定義 ( https://developer.apple.com/app-store/app-privacy-details/ ): 「"Collect" refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time.」。同じページは「if data is sent to your servers then immediately discarded after servicing the request, you do not need to disclose this in your answers in App Store Connect.」とも書いている
- PCC での取扱いについての Apple の説明 ( https://security.apple.com/blog/private-cloud-compute/ ): 「PCC deletes the user's data after fulfilling the request, and no user data is retained in any form after the response is returned.」「personal user data sent to PCC isn't accessible to anyone other than the user — not even to Apple.」
- 提供者は PCC へ送った画像と PCC が返した評価を受け取るサーバーを持たない (評価は端末内のファイルにだけ保存する)

未確認のこと:

- 場所のページで丸めた座標を Apple の地図のサービス (MapKit の `MKReverseGeocodingRequest`。iOS 26 の SDK で `CLGeocoder` の逆ジオコーディングは「Use MKReverseGeocodingRequest」として非推奨になったため、MapKit を使う) へ送ることの扱い。Apple の App Privacy のページ ( https://developer.apple.com/app-store/app-privacy-details/ 。2026-12-06 に確認) は、Apple の framework やサービスを使う場合について「If you collect data about your app from Apple frameworks or services, you should indicate what data you collect and how you use it. You are not responsible for disclosing data collected by Apple.」と書いている。提供者と提供者の委託先は座標を受け取らないため、提供者が開示する収集には当たらないと読んでいる。同じページが例に挙げる Apple の framework に MapKit が入っている。ただし、地名の変換 (`MKReverseGeocodingRequest`) を名指しした文と、Apple の側での座標の保存期間を書いた文は見つけていない。審査へ出す前に読み直す

- 上の App Privacy のページは、PCC や Apple が運用するサービスへの送信を名指しして扱っていない。「収集しない」は上の 2 つの文からの提供者の読みで、Apple が開発者のアプリの PCC の利用をこう数えると明記した文は見つけていない
- PCC の説明は Apple Intelligence の要求についてのもので、開発者のアプリからの要求に限った説明は確認できていない

端末の外へ送るものを足した時 (計測の SDK・自前のサーバー・PCC 以外の AI。どれも ADR 0004 の原則で足さない) は、この回答とプライバシーポリシー (`docs/PrivacyPolicy-ja.md` と英語の `docs/PrivacyPolicy-en.md`) を同じ変更で見直す。
