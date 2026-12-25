#!/usr/bin/env bash
# Makefile の install-device・device・test・ios の分岐のテスト。xcodebuild・xcrun・sim-boot を偽物に差し替え、
# 偽物が受け取った引数と make の出力・終了の仕方で、実機・simulator の決め方を確かめる。
# Usage: bash scripts/test/test-makefile.sh
# 一時ディレクトリだけに書き、何度実行しても同じ結果になる
set -uo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
pass=0
fail=0

# 偽のコマンド。呼ばれた引数を 1 行 1 引数で calls.log に書く (空白を含む引数が 1 つで届いたかを見分けるため)
fake_bin="$work/bin"
mkdir -p "$fake_bin" || exit 1
cat > "$fake_bin/xcodebuild" <<'EOF'
#!/usr/bin/env bash
{ echo "--- xcodebuild"; printf '%s\n' "$@"; } >> "$FAKE_CALLS"
EOF
# devicectl の一覧は、FAKE_DEVICES_JSON のファイルを --json-output の先へ写す。FAKE_DEVICES_JSON が空なら何も書かない
cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
{ echo "--- xcrun"; printf '%s\n' "$@"; } >> "$FAKE_CALLS"
if [ "${1:-}" = devicectl ] && [ "${2:-}" = list ] && [ "${3:-}" = devices ] && [ "${4:-}" = --json-output ]; then
  [ -z "${FAKE_DEVICES_JSON:-}" ] || cp "$FAKE_DEVICES_JSON" "$5"
fi
EOF
# 本物の sim-boot は simulator を起動するため、必ず偽物を先に見つけさせる。FAKE_SIM_UDID が空なら UDID を出さない
cat > "$fake_bin/sim-boot" <<'EOF'
#!/usr/bin/env bash
[ -z "${FAKE_SIM_UDID:-}" ] || echo "DEVICE_UDID=$FAKE_SIM_UDID"
EOF
chmod +x "$fake_bin"/* || exit 1

# devicectl の一覧の JSON (resolve-physical-device.sh が読む形)
fixtures="$work/fixtures"
mkdir -p "$fixtures"
echo '{"result":{"devices":[{"identifier":"SIM-1","hardwareProperties":{"reality":"simulated"},"connectionProperties":{"tunnelState":"disconnected"}},{"identifier":"PHONE-AUTO","hardwareProperties":{"reality":"physical"},"connectionProperties":{"tunnelState":"unavailable"}}]}}' > "$fixtures/one-physical.json"
echo '{"result":{"devices":[{"identifier":"SIM-1","hardwareProperties":{"reality":"simulated"},"connectionProperties":{"tunnelState":"disconnected"}}]}}' > "$fixtures/simulator-only.json"
echo '{"result":' > "$fixtures/broken.json"

# ケースごとに新しい作業ディレクトリへ Makefile と解決スクリプトを写して make を実行する (前のケースの tmp/devices.json を残さないため)。
# make が環境から拾う変数は落とし、渡す値は引数 (環境変数は env の形 NAME=VALUE、make の変数は make の引数) で渡す。
# 結果は $case_dir の make.out・make.err・calls.log と $make_code に残す
# LC_ALL=C は、recipe_failed_with が照合する make の「Error <code>」の行を、make を訳した版でも英語のまま出させるため
run_make() {
  local name="$1"
  shift
  case_dir="$work/cases/$name"
  mkdir -p "$case_dir/scripts"
  cp "$repo/Makefile" "$case_dir/Makefile"
  cp "$repo/scripts/resolve-physical-device.sh" "$case_dir/scripts/"
  : > "$case_dir/calls.log"
  local env_args=()
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do
    env_args+=("$1")
    shift
  done
  [ "${1:-}" != -- ] || shift
  (
    cd "$case_dir" || exit 99
    env -u DEVICE -u IOS_DEVICE_UDID -u DESTINATION -u SIMULATOR_UDID -u DEVELOPMENT_TEAM -u FASTLANE_TEAM_ID \
      -u MAKEFLAGS -u MAKELEVEL -u MFLAGS -u FAKE_DEVICES_JSON -u FAKE_SIM_UDID \
      LC_ALL=C PATH="$fake_bin:$PATH" FAKE_CALLS="$case_dir/calls.log" ${env_args[@]+"${env_args[@]}"} \
      make "$@" > make.out 2> make.err
  )
  make_code=$?
}

# 結果の判定。条件を満たせば PASS、満たさなければ FAIL と make の出力・呼ばれたコマンドを出す
check() {
  local description="$1"
  shift
  if "$@"; then
    echo "PASS: $description"
    pass=$((pass + 1))
  else
    echo "FAIL: $description"
    echo "  exit=${make_code}"
    sed 's/^/  stderr| /' "$case_dir/make.err"
    sed 's/^/  calls| /' "$case_dir/calls.log"
    fail=$((fail + 1))
  fi
}

# calls.log に、連続する引数の並びがあるか (例: --device と PHONE-1 が隣り合う)
calls_have_sequence() {
  # awk -v は値の中のバックスラッシュをエスケープとして解釈するため、値をそのまま渡せる環境変数で渡す
  WANT="$(printf '%s\n' "$@")" awk '
    { lines[NR] = $0 }
    END {
      n = split(ENVIRON["WANT"], wanted, "\n")
      for (i = 1; i + n - 1 <= NR; i++) {
        ok = 1
        for (j = 1; j <= n; j++) if (lines[i + j - 1] != wanted[j]) { ok = 0; break }
        if (ok) exit 0
      }
      exit 1
    }' "$case_dir/calls.log"
}

# calls.log に、引数と完全に一致する行が無いか (そのコマンド・引数が呼ばれていないか)
calls_lack() {
  # grep の失敗 (exit 2) を「無い」と読まないよう、exit 1 だけを真にする
  grep -qxF -- "$1" "$case_dir/calls.log"
  [ "$?" -eq 1 ]
}

# make の標準エラーに文言があるか
stderr_has() {
  grep -qF -- "$1" "$case_dir/make.err"
}

# make の標準エラーに文言が無いか
stderr_lacks() {
  grep -qF -- "$1" "$case_dir/make.err"
  [ "$?" -eq 1 ]
}

# make は recipe の終了コードを「Error <code>」と書いて自分は 2 で終わるため、recipe の終了コードはこの文言で見る
# (行の前半は make の版で違う。3.81 は「make: *** [install-device] Error 3」、4.x は「make: *** [Makefile:<行番号>: install-device] Error 3」)
recipe_failed_with() {
  [ "$make_code" -ne 0 ] && grep -qE "\] Error $1\$" "$case_dir/make.err"
}

# make が成功し、引数の端末にアプリを入れて起動したか
installed_to() {
  [ "$make_code" -eq 0 ] \
    && calls_have_sequence install app --device "$1" \
    && calls_have_sequence process launch --device "$1" com.bannzai.syashin-de-furikaeru
}

# アプリを入れることも起動することもしなかったか
not_installed() {
  calls_lack install && calls_lack launch
}

# ---- install-device: インストール先の優先順 (DEVICE > IOS_DEVICE_UDID > 自動解決) ----

run_make device-over-udid IOS_DEVICE_UDID=PHONE-ENV FAKE_DEVICES_JSON="$fixtures/one-physical.json" -- install-device DEVELOPMENT_TEAM=TEAM DEVICE=PHONE-ARG
check "DEVICE と IOS_DEVICE_UDID の両方がある時は DEVICE に入れる" installed_to PHONE-ARG
check "DEVICE と IOS_DEVICE_UDID の両方がある時は IOS_DEVICE_UDID に入れない" calls_lack PHONE-ENV
check "DEVICE がある時は devicectl の一覧を取らない" calls_lack list

run_make udid-over-auto IOS_DEVICE_UDID=PHONE-ENV FAKE_DEVICES_JSON="$fixtures/one-physical.json" -- install-device DEVELOPMENT_TEAM=TEAM
check "DEVICE が無く IOS_DEVICE_UDID がある時は IOS_DEVICE_UDID に入れる" installed_to PHONE-ENV
check "IOS_DEVICE_UDID がある時は devicectl の一覧を取らない" calls_lack list

run_make empty-device-falls-to-udid IOS_DEVICE_UDID=PHONE-ENV -- install-device DEVELOPMENT_TEAM=TEAM DEVICE=
check "DEVICE が空文字の時は IOS_DEVICE_UDID に入れる" installed_to PHONE-ENV

run_make auto-resolve FAKE_DEVICES_JSON="$fixtures/one-physical.json" -- install-device DEVELOPMENT_TEAM=TEAM
check "DEVICE も IOS_DEVICE_UDID も無い時は devicectl の一覧から決めた実機に入れる" installed_to PHONE-AUTO
check "自動解決では devicectl の一覧を tmp/devices.json に書かせる" calls_have_sequence devicectl list devices --json-output tmp/devices.json

# ---- install-device: 解決スクリプトの終了コードの扱い ----

run_make resolver-exit-1 FAKE_DEVICES_JSON="$fixtures/simulator-only.json" -- install-device DEVELOPMENT_TEAM=TEAM
check "実機を決められない (解決スクリプトが exit 1) 時は「実機が見つかりません」で止まる" stderr_has "Error: 実機が見つかりません"
check "実機を決められない時は recipe が exit 1 で終わる" recipe_failed_with 1
check "実機を決められない時はインストールも起動もしない" not_installed

run_make resolver-exit-2 FAKE_DEVICES_JSON= -- install-device DEVELOPMENT_TEAM=TEAM
check "devicectl が一覧のファイルを書かなかった (解決スクリプトが exit 2) 時は exit 2 のまま止まる" recipe_failed_with 2
check "解決スクリプトが exit 2 の時は「実機が見つかりません」に進まない" stderr_lacks "実機が見つかりません"
check "解決スクリプトが exit 2 の時はインストールも起動もしない" not_installed

run_make resolver-exit-3 FAKE_DEVICES_JSON="$fixtures/broken.json" -- install-device DEVELOPMENT_TEAM=TEAM
check "一覧を JSON として読めない (解決スクリプトが exit 3) 時は exit 3 のまま止まる" recipe_failed_with 3
check "解決スクリプトが exit 3 の時は「実機が見つかりません」に進まない" stderr_lacks "実機が見つかりません"
check "解決スクリプトが exit 3 の時はインストールも起動もしない" not_installed

# ---- test: destination の 2 条件 (空でない・UDID が入っている) ----

run_make test-destination-empty -- test DESTINATION=
check "DESTINATION が空の時は simulator を解決できないエラーで止まる" stderr_has "Error: sim-boot で Simulator を解決できません"
check "DESTINATION が空の時は recipe が exit 1 で終わる" recipe_failed_with 1
check "DESTINATION が空の時は xcodebuild を呼ばない" calls_lack "--- xcodebuild"

run_make test-udid-unresolved FAKE_SIM_UDID= -- test
check "sim-boot が UDID を出さない (destination が platform=iOS Simulator,id= のまま) 時はエラーで止まる" stderr_has "Error: sim-boot で Simulator を解決できません"
check "UDID が無い時は recipe が exit 1 で終わる" recipe_failed_with 1
check "UDID が無い時は xcodebuild を呼ばない" calls_lack "--- xcodebuild"

run_make test-udid-from-sim-boot FAKE_SIM_UDID=SIM-UDID-1 -- test
check "sim-boot が UDID を出した時はその simulator でテストする" \
  calls_have_sequence test -project SyashinDeFurikaeru.xcodeproj -scheme SyashinDeFurikaeru -derivedDataPath tmp/DerivedData -destination "platform=iOS Simulator,id=SIM-UDID-1" -testLanguage en -testRegion US -skip-testing:SyashinDeFurikaeruTests/AppScreenSnapshotTests CODE_SIGNING_ALLOWED=NO
check "sim-boot が UDID を出した時は make が成功する" test "$make_code" -eq 0

run_make test-destination-given FAKE_SIM_UDID=SIM-UDID-1 -- test "DESTINATION=platform=iOS Simulator,name=iPhone 17"
check "DESTINATION を指定した時は sim-boot の UDID ではなく指定の destination でテストする" \
  calls_have_sequence -destination "platform=iOS Simulator,name=iPhone 17"
check "DESTINATION を指定した時は sim-boot の UDID を使わない" calls_lack "platform=iOS Simulator,id=SIM-UDID-1"
check "DESTINATION を指定した時は make が成功する" test "$make_code" -eq 0

# ---- device: 署名の Team ID (install-device の前段) ----

run_make device-team-empty -- device
check "DEVELOPMENT_TEAM も FASTLANE_TEAM_ID も無い時は Team ID が空のエラーで止まる" stderr_has "Error: DEVELOPMENT_TEAM が空です"
check "Team ID が空の時は recipe が exit 1 で終わる" recipe_failed_with 1
check "Team ID が空の時は xcodebuild を呼ばない" calls_lack "--- xcodebuild"

run_make install-device-team-empty IOS_DEVICE_UDID=PHONE-ENV -- install-device
check "Team ID が空の時は install-device も Team ID が空のエラーで止まる" stderr_has "Error: DEVELOPMENT_TEAM が空です"
check "Team ID が空の時は install-device が exit 1 で終わる" recipe_failed_with 1
check "Team ID が空の時は install-device もインストールに進まない" not_installed

run_make device-team-from-fastlane FASTLANE_TEAM_ID=TEAM-FASTLANE -- device
check "DEVELOPMENT_TEAM が無い時は FASTLANE_TEAM_ID の Team ID で署名する" calls_have_sequence DEVELOPMENT_TEAM=TEAM-FASTLANE build

run_make device-team-given FASTLANE_TEAM_ID=TEAM-FASTLANE -- device DEVELOPMENT_TEAM=TEAM-ARG
check "DEVELOPMENT_TEAM を指定した時は FASTLANE_TEAM_ID より優先する" calls_have_sequence DEVELOPMENT_TEAM=TEAM-ARG build

# ---- ios: simulator の UDID ----

run_make ios-udid-unresolved FAKE_SIM_UDID= -- ios
check "sim-boot が UDID を出さない時は ios が simulator を解決できないエラーで止まる" stderr_has "Error: sim-boot で Simulator を解決できません"
check "UDID が無い時は ios が exit 1 で終わる" recipe_failed_with 1
check "UDID が無い時は simulator に入れない" calls_lack simctl

run_make ios-udid-from-sim-boot FAKE_SIM_UDID=SIM-UDID-1 -- ios
check "sim-boot が UDID を出した時はその simulator に入れて起動する" \
  calls_have_sequence simctl launch SIM-UDID-1 com.bannzai.syashin-de-furikaeru
check "sim-boot が UDID を出した時は simulator 向けのビルドを入れる" \
  calls_have_sequence simctl install SIM-UDID-1 tmp/DerivedData/Build/Products/Debug-iphonesimulator/SyashinDeFurikaeru.app

echo "passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
