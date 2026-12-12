#!/usr/bin/env bash
# scripts/check-landing-page-loaded-urls.py のテスト。ページの外の URL を読み込む HTML・CSS で落ち、ページの中だけを読み込むものとリンクで通ることを確かめる。
# Usage: bash scripts/test/test-check-landing-page-loaded-urls.sh
# 一時ディレクトリだけに書き、何度実行しても同じ結果になる
set -uo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/check-landing-page-loaded-urls.py"
work="$(mktemp -d)"
pass=0
fail=0

# 中身を書いたファイルを確かめさせ、exit code を期待と比べる
expect() {
  local description="$1" expected_code="$2" file_name="$3" content="$4"
  local code
  printf '%s\n' "$content" > "$work/$file_name"
  python3 "$script" "$work/$file_name" > /dev/null 2>&1
  code=$?
  if [ "$code" -eq "$expected_code" ]; then
    echo "PASS: $description"
    pass=$((pass + 1))
  else
    echo "FAIL: ${description} (exit=${code} / 期待は exit=${expected_code})"
    fail=$((fail + 1))
  fi
}

expect "ページの中の画像・スタイルだけを読み込む HTML は通る" 0 page.html '<link rel="stylesheet" href="/syashin-de-furikaeru/assets/landing.css"><img src="/syashin-de-furikaeru/assets/screens/ja/monthly.jpg" alt="月ごと">'
expect "外へのリンク・mailto のリンクは読み込まないため通る" 0 page.html '<a href="https://example.com/">外</a><a href="mailto:someone@example.com">問い合わせ</a>'
expect "外の画像で落ちる" 1 page.html '<img src="https://example.com/x.png">'
expect "alt の中に > がある時も、その後ろの外の画像で落ちる" 1 page.html '<img alt="a > b" src="https://example.com/x.png">'
expect "単引用符の属性の外の画像で落ちる" 1 page.html "<img src='https://example.com/x.png'>"
expect "スキームを省いた外のスクリプトで落ちる" 1 page.html '<script src="//example.com/x.js"></script>'
expect "srcset の 2 つ目の外の画像で落ちる" 1 page.html '<img src="/a.jpg" srcset="/a.jpg 1x, https://example.com/a2.jpg 2x">'
expect "文字参照で書いた外の画像で落ちる" 1 page.html '<img src="&#104;ttps://example.com/x.png">'
expect "style 属性の外の背景画像で落ちる" 1 page.html '<div style="background: url(https://example.com/x.png)"></div>'
expect "<style> の中の外の書体で落ちる" 1 page.html "<style>@font-face{src:url('https://example.com/f.ttf')}</style>"
expect "外のスタイルシートの link で落ちる" 1 page.html '<link rel="stylesheet" href="https://example.com/x.css">'
expect "スキームを省いた外の書体の link で落ちる" 1 page.html '<link rel="preload" as="font" href="//example.com/f.woff2">'
expect "ブラウザが // と読む /\\ で始まる外の画像で落ちる" 1 page.html '<img src="/\example.com/x.png">'
expect "\\/ で始まる外の画像で落ちる" 1 page.html '<img src="\/example.com/x.png">'
expect "タブを挟んだ / / で始まる外の画像で落ちる" 1 page.html '<img src="/&#9;/example.com/x.png">'
expect "base で相対 URL の向き先を外に変えると落ちる" 1 page.html '<base href="https://example.com/"><img src="x.png">'
expect "data: の画像で落ちる (ページの中を指すと言い切れないため)" 1 page.html '<img src="data:image/png;base64,AAAA">'
expect "source の外の画像で落ちる" 1 page.html '<picture><source srcset="https://example.com/x.webp"><img src="/x.png"></picture>'
expect "video の poster の外の画像で落ちる" 1 page.html '<video poster="https://example.com/p.jpg"></video>'
expect "ページの中の相対パス (./ と ../) は通る" 0 page.html '<img src="./a.jpg"><img src="../b.jpg">'
expect "iframe の srcdoc の中の外の画像で落ちる" 1 page.html '<iframe srcdoc="&lt;img src=&quot;https://example.com/x.png&quot;&gt;"></iframe>'
expect "body の background の外の画像で落ちる" 1 page.html '<body background="https://example.com/x.png"></body>'
expect "SVG の script の href の外のスクリプトで落ちる" 1 page.html '<svg><script href="https://example.com/x.js"></script></svg>'
expect "SVG の script の xlink:href のスキームを省いた外のスクリプトで落ちる" 1 page.html '<svg><script xlink:href="//example.com/x.js"></script></svg>'
expect "style 属性の image-set の文字列の外の画像で落ちる" 1 page.html '<div style="background-image:image-set(&quot;https://example.com/x.png&quot; 1x)"></div>'
expect "コロンを含む alt や aria-label の文は通る" 0 page.html '<img src="/a.jpg" alt="Note: 3,482 photos" aria-label="Top month: August">'
expect "ページの中の書体だけを読み込む CSS は通る" 0 page.css '@font-face{src:url("fonts/Unbounded-Black.ttf")}'
expect "CSS の単引用符の外の書体で落ちる" 1 page.css "@font-face{src:url('https://example.com/f.ttf')}"
expect "CSS の空白を挟んだ外の書体で落ちる" 1 page.css '@font-face{src:url( "//example.com/f.ttf" )}'
expect "CSS のエスケープで書いたスキームの外の書体で落ちる" 1 page.css '@font-face{src:url("htt\70s://example.com/f.ttf")}'
expect "CSS のコメントで区切った @import の外のスタイルで落ちる" 1 page.css '@import/**/"https://example.com/x.css";'
expect "CSS のコメントの中の外の URL は読み込まないため通る" 0 page.css '/* url(https://example.com/x.png) */ body{background:url("fonts/a.png")}'
expect "CSS の image-set の文字列の外の画像で落ちる" 1 page.css 'body{background-image:image-set("https://example.com/x.png" 1x)}'
expect "CSS の image-set のエスケープで書いたスキームの外の画像で落ちる" 1 page.css 'body{background-image:image-set("htt\70s://example.com/x.png" 1x)}'
expect "CSS の書体の名前の文字列は通る" 0 page.css 'body{font-family:"Zen Kaku Gothic New", sans-serif; content:"Note: \201C"}'
expect "CSS の引用符なしの url のエスケープで書いた // の外の画像で落ちる" 1 page.css 'a{background:url(/\2f e.com/x.png)}'
expect "CSS の @import の外のスタイルで落ちる" 1 page.css '@import "https://example.com/x.css";'

python3 "$script" > /dev/null 2>&1
code=$?
if [ "$code" -eq 2 ]; then
  echo "PASS: 引数が無い時は exit 2"
  pass=$((pass + 1))
else
  echo "FAIL: 引数が無い時は exit 2 (exit=${code})"
  fail=$((fail + 1))
fi

echo "pass=${pass} fail=${fail}"
[ "$fail" -eq 0 ]
