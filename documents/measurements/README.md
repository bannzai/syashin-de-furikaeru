# 実測の記録

PCC の実測 (実機で候補を PCC に渡し、通った回数・1 枚あたりの応答時間・エラーを記録したもの) と、忘年会で使った記録の置き場。

- PCC の実測: 開発者メニューの「PCC の実測」で書き出した JSON を `pcc-<YYYY-MM-DD>.json` で置き、読み取った結果 (通った回数・応答時間の中央値と最大・エラーの種類) を `pcc-<YYYY-MM-DD>.md` に書く
- 忘年会で使った記録: `party-<YYYY-MM-DD>.md` に日付と場の反応を書く

## PCC の実測の JSON の置き方

1. 実機で開発者メニューの「PCC の実測」を開き、実測を終えた後 (上限に達した・やめた時を含む) に「記録を JSON で書き出す」から共有シートで Mac へ送る (AirDrop 等)。ファイル名は `pcc-<始めた日>.json` で付く
2. `usesSampleEvaluation` が `true` の記録は PCC を呼んでいないため置かない。`usesSamplePhotos` が `true` の記録は今年の写真ではないため、置く時は `.md` にその旨を書く
3. 同じ日に 2 回以上測った時は、2 回目から `pcc-<YYYY-MM-DD>-2.json` のように番号を付ける
4. このリポジトリは public のため、置く前に `tuning.commentInstructions` (開発者メニューで書き換えられる指示文) を読む。指示文には書き換えた人の文が入り得るため、人の名前・住所や店の名前のように個人や場所を特定できる記述があれば、その文字列を消してから置く

## PCC の実測の JSON の読み方

写真そのもの・写真ライブラリの識別子・PCC が返した評価の中身 (点数・賞の名前・講評)・PCC の失敗の説明は入っていない (アプリが書き出さない)。

| キー | 中身 |
| --- | --- |
| `startedAt` | 実測を始めた時刻 (ISO 8601) |
| `usesSamplePhotos` / `usesSampleEvaluation` | 見本の写真・見本の評価を使ったか |
| `tuning` | 実測に使った調整する値 (`RecapTuning`) |
| `deviceModel` / `osVersion` | 端末の機種の識別子 (例: `iPhone17,1`) と OS の版 |
| `results[]` | 写真 1 枚ごとの結果。`order` の小さい順 |
| `results[].order` | 候補の中での順番 (1 から。撮影日時の新しい順) |
| `results[].responseSeconds` | PCC の呼び出しにかかった秒数 (画像の読み出しを含めない)。画像を読めず PCC を呼ばなかった時は無い |
| `results[].errorKind` | 評価が得られなかった理由の種類 (`imageLoadFailed`・`quotaLimitReached`・`timedOut`・`networkFailure`・`serviceUnavailable`・`guardrailViolation` (安全のための制限に当たった)・`refusal` (モデルが断った)・`other`)。評価が得られた時は無い |
| `results[].errorDescription` | 画像を読めなかった時 (`imageLoadFailed`) の説明 (写真ライブラリが返したエラーの domain と code)。PCC の失敗の説明は、写真の内容に触れる文が入らないことを確かめられないため書き出さない (画面の「最後のエラー」には出る) |
| `results[].quotaResetDate` | 上限に達した時の、上限が解ける時刻 |

- 通った回数は `errorKind` の無い要素の数、失敗した回数は `errorKind` のある要素の数
- 応答時間の中央値と最大は、`errorKind` の無い要素の `responseSeconds` だけで出す (打ち切った呼び出しは打ち切りの秒数に張り付くため。開発者メニューの画面の集計と同じ)
- 上限に達した実測では、`errorKind` が `quotaLimitReached` の要素が 1 つだけある。`results` は `order` の順に並べるため、同時に呼ぶ数 (`tuning.concurrentRequestCount`) が 2 以上の時は、上限の要素が最後になるとは限らない。その日に評価できた枚数の下限は、`errorKind` の無い要素の数
- 打ち切った呼び出し (`timedOut`) の後は、PCC の側で呼び出しが続いているかを確かめずに次の写真を渡す (PCC が打ち切りに応じるかは確かめていない)。打ち切りが出た実測の応答時間は、前の呼び出しと重なった値かもしれないため、`.md` にその旨を書く
- 途中でやめた実測と上限に達した実測でも、やめた時点で進行中だった PCC の呼び出しが PCC の側で続いているかは確かめていない。その直後に始めた実測は、打ち切りが出ていなくても応答時間が前の実測の呼び出しと重なった値かもしれないため、`.md` にその旨を書く

合格の線は `documents/DIRECTION.md`「判定基準」が正。
