#!/usr/bin/env bash
# scripts/convert-natural-earth-land.py のテスト。小さな GeoJSON を変換して、出力のバイト列と sha256 の確かめを見る。
# Usage: bash scripts/test/test-convert-natural-earth-land.sh
# 一時ディレクトリだけに書き、何度実行しても同じ結果になる
set -uo pipefail

script="$(cd "$(dirname "$0")/.." && pwd)/convert-natural-earth-land.py"
work="$(mktemp -d)"
pass=0
fail=0

# 期待する値と実際の値を比べて数える
expect() {
  local description="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: $description (expected: $expected, actual: $actual)"
  fi
}

# Polygon 1 つ (外周 4 点。2 点目と 3 点目は 1/100 度に丸めると同じ点) と、MultiPolygon 1 つ (外周 3 点と、丸めると 2 点になる面にならない輪)
cat > "$work/land.geojson" <<'JSON'
{"type":"FeatureCollection","features":[
{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[139.5,35.3],[139.551,35.301],[139.549,35.299],[-118.24,-34.05]]]}},
{"type":"Feature","properties":{},"geometry":{"type":"MultiPolygon","coordinates":[[[[0,0],[1,0],[0,1]]],[[[2,2],[2.001,2.001],[3,3]]]]}}
]}
JSON

python3 -I "$script" "$work/land.geojson" "$work/land.bin" "$(shasum -a 256 "$work/land.geojson" | cut -d' ' -f1)"
expect "sha256 が合う時は書いて 0 で終わる" "0" "$?"
# 1 つ目の輪: 3 点 (13950,3530) (13955,3530) (-11824,-3405)。2 つ目の輪: 3 点 (0,0) (100,0) (0,100)。面にならない輪は入らない
expect "輪ごとの点の数と 1/100 度の点" "03000000$(printf '%s' 7e36 ca0d 8336 ca0d d0d1 b3f2)03000000$(printf '%s' 0000 0000 6400 0000 0000 6400)" "$(xxd -p "$work/land.bin" | tr -d '\n')"

rm -f "$work/other.bin"
python3 -I "$script" "$work/land.geojson" "$work/other.bin" "0000" 2>/dev/null
expect "sha256 が違う時は 0 以外で終わる" "1" "$?"
expect "sha256 が違う時は書かない" "no" "$([ -e "$work/other.bin" ] && echo yes || echo no)"

echo "PASS: $pass, FAIL: $fail"
[ "$fail" -eq 0 ]
