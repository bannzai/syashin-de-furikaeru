#!/usr/bin/env bash
# .github/workflows/human-verification-check.yml の run スクリプトを取り出して実行し、PR body の「## 人間が確認」の判定を確かめる。
# Usage: bash scripts/test/test-human-verification-check.sh
# 一時ディレクトリだけに書き、何度実行しても同じ結果になる
set -uo pipefail

workflow="$(cd "$(dirname "$0")/../.." && pwd)/.github/workflows/human-verification-check.yml"
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
check_script="$work/check.sh"
pass=0
fail=0

# run: | は job の最後の step の最後のキーのため、それより後の全行が run スクリプトの本体。行頭の 10 文字の字下げを外す
sed -n '/^ *run: |$/,$p' "$workflow" | tail -n +2 | sed 's/^          //' > "$check_script"
[ -s "$check_script" ] || { echo "FAIL: $workflow から run スクリプトを取り出せない"; exit 1; }

# PR_BODY に body を入れて run スクリプトを実行し、終了コードが期待どおりなら PASS、違えば FAIL と出力を出して pass / fail を数える。
# 引数: 期待する終了コード・テストの説明・PR body。副作用: 出力を $work/out.log に上書きする (直後の expect_output が読む)
# workflow の run step は shell を指定していないため、GitHub Actions が使う bash -e {0} と同じ形で実行する
# (出典: https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_iddefaultsrunshell の表の「Unspecified」の行)
expect() {
  local expected_code="$1" description="$2" body="$3" code=0
  PR_BODY="$body" bash -e "$check_script" > "$work/out.log" 2>&1 || code=$?
  if [ "$code" -eq "$expected_code" ]; then
    echo "PASS: $description"
    pass=$((pass + 1))
  else
    echo "FAIL: $description (exit=${code} / 期待は exit=${expected_code})"
    sed 's/^/  | /' "$work/out.log"
    fail=$((fail + 1))
  fi
}

# 直前の expect の出力 ($work/out.log) に文言があれば PASS、無ければ FAIL として pass / fail を数える。引数: テストの説明・探す文言
expect_output() {
  local description="$1" text="$2"
  if grep -qF -- "$text" "$work/out.log"; then
    echo "PASS: $description"
    pass=$((pass + 1))
  else
    echo "FAIL: $description (出力に「${text}」が無い)"
    sed 's/^/  | /' "$work/out.log"
    fail=$((fail + 1))
  fi
}

# ---- セクションが無い body は対象外 ----

expect 0 "「## 人間が確認」が無い body は対象外として成功する" '## 概要

変更の説明

## やったこと

- [ ] 別のセクションの未チェックは見ない'
expect_output "セクションが無い時は対象外だと出す" "セクションが無いためチェック対象外です"

expect 0 "空の body は対象外として成功する" ''

expect 0 "見出しの後ろに文字が続く「## 人間が確認する」はセクションに数えない" '## 人間が確認する

- [ ] 見出しの名前が違う'

# ---- 未チェックの件数 (0 件・1 件・2 件) ----

expect 0 "未チェックが 0 件 (全部チェック済み) なら成功する" '## 人間が確認

- [x] 実機で確かめた
- [X] 見た目を確かめた'
expect_output "全部チェック済みの時はそう出す" "すべてチェック済みです"

expect 0 "チェックボックスが 1 つも無いセクションは成功する" '## 人間が確認

なし'

expect 1 "未チェックが 1 件なら失敗する" '## 人間が確認

- [x] 実機で確かめた
- [ ] 見た目を確かめる'
expect_output "未チェックが 1 件の時は件数を出す" "未チェック項目が 1 件あります"
expect_output "未チェックの行を出す" "- [ ] 見た目を確かめる"

expect 1 "未チェックが 2 件なら失敗し、2 件と数える" '## 人間が確認

- [ ] 1 つ目
- [ ] 2 つ目'
expect_output "未チェックが 2 件の時は件数を出す" "未チェック項目が 2 件あります"

# 行末の空白は書いたままだと整形で消えるため、printf で作る
expect 0 "見出しの行末に空白があってもセクションとして読み、チェック済みなら成功する" "$(printf '## 人間が確認  \n\n- [x] 確かめた\n')"
expect_output "見出しの行末に空白がある時もセクションを読んで全部チェック済みと出す" "すべてチェック済みです"

expect 1 "見出しの行末に空白があってもセクションとして読み、未チェックを見つける" "$(printf '## 人間が確認  \n\n- [ ] 確かめる\n')"

# ---- CRLF の本文 ----

expect 1 "CRLF の body でも未チェックを見つける" "$(printf '## 人間が確認\r\n\r\n- [ ] 実機で確かめる\r\n')"

expect 0 "CRLF の body で全部チェック済みなら成功する" "$(printf '## 人間が確認\r\n\r\n- [x] 確かめた\r\n\r\n## 次のセクション\r\n\r\n- [ ] 対象外\r\n')"
expect_output "CRLF の body でもセクションを読んで全部チェック済みと出す" "すべてチェック済みです"

# ---- リストの形 ----

expect 1 "番号付きリスト (1.) の未チェックを見つける" '## 人間が確認

1. [ ] 番号付きの未チェック'

expect 1 "番号付きリスト (1)) の未チェックを見つける" '## 人間が確認

1) [ ] 括弧の番号付きの未チェック'

expect 1 "2 桁の番号付きリストの未チェックを見つける" '## 人間が確認

10. [ ] 10 番目の未チェック'

expect 0 "番号付きリストが全部チェック済みなら成功する" '## 人間が確認

1. [x] 確かめた
2. [x] もう 1 つ確かめた'

expect 1 "アスタリスクのリストで字下げした未チェックを見つける" '## 人間が確認

  * [ ] 字下げした未チェック'

expect 1 "プラスのリストの未チェックを見つける" '## 人間が確認

+ [ ] プラスの未チェック'

expect 0 "リストの印が無い「[ ]」は項目に数えない" '## 人間が確認

[ ] リストの印が無い'

expect 0 "チェックボックスを外して取り消し線にした項目は未チェックに数えない" '## 人間が確認

- ~~owner の確認待ち: 設定を変える~~ 消した理由: agent が済ませた'

# ---- セクションの範囲 ----

expect 0 "後続の「## 」見出しより下の未チェックは対象外" '## 人間が確認

- [x] 確かめた

## やらないこと

- [ ] 対象外の未チェック'

expect 1 "後続の見出しがあっても、セクションの中の未チェックは見つける" '## 人間が確認

- [ ] セクションの中の未チェック

## やらないこと

- [x] 対象外'

expect 1 "「### 」の小見出しはセクションを終わらせず、その下の未チェックも見つける" '## 人間が確認

### 実機

- [ ] 小見出しの下の未チェック'

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
