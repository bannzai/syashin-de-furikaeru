# 0002. 写真の評価は Private Cloud Compute だけで行い、サーバー・DB・計測の SDK を持たない

## Status
Superseded by ADR 0004 (`0004-keep-photo-data-within-apple.md`。2026-12-10)。もとは Accepted (2026-12-05)

## Context
写真の中身を読んで講評を書くには、画像を受け取れるモデルが要る。選べるのは、端末内のモデル、Apple の Private Cloud Compute (PCC)、Apple 以外の外部の API の 3 つ。owner は「AIはPCCオンリー」と決めた ( https://github.com/bannzai/IdeaMemo/issues/418#issuecomment-7437400733 )。扱うのは利用者の 1 年分の写真で、端末の外へ出す先を増やすほど、同意の画面・プライバシーポリシー・App Privacy の回答が増える。

1 年分の写真 (数千枚になりうる) をそのまま PCC へ渡すことはできない。PCC のモデルが 1 回に受け取れる量は 32K トークンで、1 日に呼べる回数の上限は公開されていない (起票元の issue が 2026-12-05 に調べた範囲)。

## Decision
- 写真の中身の評価は PCC だけに任せる。端末内のモデル・Vision による中身の採点・Apple 以外の外部のサービスは使わない (当時の規約。今は `.claude/rules/keep-photo-data-within-apple.md` が置き換えた)
- PCC に渡す前に、端末内で写真の日時・お気に入りの印・種類の情報だけを使って候補を絞る。絞る段では画像の中身を読まない
- サーバー・DB・認証を持たない。保存するのは PCC が返した評価の一覧だけで、端末内のファイルに置く (形: `documents/design/data-structure/2026-12-05.html`)
- 計測とクラッシュ収集の SDK (Firebase 等) を入れない。ダウンロード数は App Store Connect の値で見る
- PCC を使えない時 (対応していない端末・上限・通信できない) は、ほかの AI に替えず、理由を伝える画面を出す

## Consequences

**良い点:**
- 写真が端末の外へ出る先が Apple の PCC の 1 つだけで、利用者への説明が 1 文で済む
- サーバーの費用と運用が無い

**悪い点 / 引き受けるリスク:**
- Apple Intelligence に対応した端末でしか動かない
- 1 日の上限が非公開のため、候補の枚数は実機での実測 (`documents/measurements/`) で決める。実測が 10 枚に届かない時は、この決定を実装側で変えず、起票元のセッションに進め方を聞く
- アプリの中の利用の様子 (何人が最後まで評価を終えたか等) は計測できない
- 利用者の評価は端末の中にしか無く、機種変更で引き継がれない
