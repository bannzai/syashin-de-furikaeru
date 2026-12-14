#!/usr/bin/env bash
# scripts/people-page-measurement/ の remove-face-images.py と copy-landmark-guard.py のテスト。
# 小さな Swift のソースを書き換えさせて、書き換えた結果と、書き換える所が 1 か所に決まらない時に何も書かずに 1 で終わることを見る。
# 今のアプリのソース (RecapHomeView.swift・FaceRecognition.swift) にも当て、ソースを変えた時に外す所が見つからなくなったら落ちるようにする。
# Usage: bash scripts/test/test-people-page-measurement.sh
# 一時ディレクトリだけに書き、何度実行しても同じ結果になる
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
remove="$root/scripts/people-page-measurement/remove-face-images.py"
copy="$root/scripts/people-page-measurement/copy-landmark-guard.py"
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

# RecapSources.live の形 (最後の引数が顔を切り抜く loadFaceImage)
live_source() {
  cat <<'SWIFT'
    RecapSources(
        loadFaceImage: { face in
            guard let image = try? await loadPhotoImage(localIdentifier: face.assetLocalIdentifier) else { return nil }
            return croppedFaceImage(image: image, face: face)
        }
    )
}
SWIFT
}

# --- remove-face-images.py

live_source > "$work/home.swift"
python3 -I "$remove" "$work/home.swift"
expect "remove: 1 か所の時は 0 で終わる" "0" "$?"
expect "remove: 顔を切り抜く処理を nil を返す処理に置き換える" "$(printf '%s\n' '    RecapSources(' '        loadFaceImage: { _ in nil }' '    )' '}')" "$(cat "$work/home.swift")"

cp "$work/home.swift" "$work/home-removed.swift"
python3 -I "$remove" "$work/home.swift" 2>/dev/null
expect "remove: 外した後のソース (外す所が 0 か所) は 1 で終わる" "1" "$?"
expect "remove: 0 か所の時は書かない" "same" "$(cmp -s "$work/home.swift" "$work/home-removed.swift" && echo same || echo changed)"

{ live_source; live_source; } > "$work/home-twice.swift"
cp "$work/home-twice.swift" "$work/home-twice-before.swift"
python3 -I "$remove" "$work/home-twice.swift" 2>/dev/null
expect "remove: 外す所が 2 か所の時は 1 で終わる" "1" "$?"
expect "remove: 2 か所の時は書かない" "same" "$(cmp -s "$work/home-twice.swift" "$work/home-twice-before.swift" && echo same || echo changed)"

cp "$root/SyashinDeFurikaeru/RecapPlayer/RecapHomeView.swift" "$work/RecapHomeView.swift"
python3 -I "$remove" "$work/RecapHomeView.swift"
expect "remove: 今のアプリの RecapHomeView.swift から外せる" "0" "$?"
expect "remove: 今のアプリの RecapHomeView.swift に切り抜く処理が残らない" "0" "$(grep -c 'croppedFaceImage(image: image, face: face)' "$work/RecapHomeView.swift")"

# --- copy-landmark-guard.py

# このブランチの sfaceInput の形 (壊れた点を外す guard の後に、写る先を作る行)
guard_block="$(printf '%s\n' '    guard' '        [(0, 0), (side, 0)].allSatisfy({ x, y in true })' '    else { return nil }')"
input_line='    var input = [Float](repeating: 0, count: 3 * side * side)'
printf '%s\n%s\n' "$guard_block" "$input_line" > "$work/branch.swift"
printf '%s\n' "$input_line" > "$work/before.swift"

python3 -I "$copy" "$work/branch.swift" "$work/before.swift"
expect "copy: guard 1 つ・写す先 1 行の時は 0 で終わる" "0" "$?"
expect "copy: 写す先の行の前に guard を足す" "$(cat "$work/branch.swift")" "$(cat "$work/before.swift")"

cp "$work/before.swift" "$work/before-copied.swift"
python3 -I "$copy" "$work/branch.swift" "$work/before.swift"
expect "copy: 既に guard があるソースでも 0 で終わる" "0" "$?"
expect "copy: 既に guard があるソースは変えない (冪等)" "same" "$(cmp -s "$work/before.swift" "$work/before-copied.swift" && echo same || echo changed)"

# 1 か所に決まらない入力ごとに、1 で終わり写す先を書かないことを見る
expect_refused() {
  local description="$1" branch="$2" before="$3"
  printf '%s\n' "$branch" > "$work/refused-branch.swift"
  printf '%s\n' "$before" > "$work/refused-before.swift"
  cp "$work/refused-before.swift" "$work/refused-before-original.swift"
  python3 -I "$copy" "$work/refused-branch.swift" "$work/refused-before.swift" 2>/dev/null
  expect "copy: $description は 1 で終わる" "1" "$?"
  expect "copy: $description は書かない" "same" "$(cmp -s "$work/refused-before.swift" "$work/refused-before-original.swift" && echo same || echo changed)"
}
expect_refused "guard が 0 個" "$input_line" "$input_line"
expect_refused "guard が 2 個" "$(printf '%s\n%s\n%s' "$guard_block" "$guard_block" "$input_line")" "$input_line"
expect_refused "写す先の行が 0 行" "$(printf '%s\n%s' "$guard_block" "$input_line")" "    let other = 0"
expect_refused "写す先の行が 2 行" "$(printf '%s\n%s' "$guard_block" "$input_line")" "$(printf '%s\n%s' "$input_line" "$input_line")"

printf '%s\n' "$input_line" > "$work/FaceRecognition-before.swift"
python3 -I "$copy" "$root/SyashinDeFurikaeru/Recap/FaceRecognition.swift" "$work/FaceRecognition-before.swift"
expect "copy: 今のアプリの FaceRecognition.swift から guard を 1 つ写せる" "0" "$?"

echo "PASS: $pass, FAIL: $fail"
[ "$fail" -eq 0 ]
