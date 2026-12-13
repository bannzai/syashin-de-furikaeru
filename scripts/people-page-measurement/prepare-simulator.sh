#!/usr/bin/env bash
# 人のページが出るまでを simulator で測る準備をする。余った Mac (simctl を使える macOS) で動かす。
# simtunnel (GitHub Actions の runner 上の simulator) では simctl addmedia を使えないため、顔のある写真を入れられない。
#
# 使い方:
#   prepare-simulator.sh photos <作業のディレクトリ> <simulator の UDID> [写真の枚数の上限]
#     顔のある公開の写真 (scripts/face-measurement/dataset.json) を Wikimedia Commons から取り、
#     撮った日時を今年に書き換えた写しを simulator の写真ライブラリに入れる。
#     写真は <作業のディレクトリ> と simulator の中にだけ置き、リポジトリ・PR・issue・artifact に入れない。
#     冪等でない: simctl addmedia は同じ写真を入れ直すと写真ライブラリに重ねて足す (重複を避ける指定が simctl に無い)。
#     入れ直す時は simulator を erase してから実行する
#   prepare-simulator.sh app <作業のディレクトリ> <simulator の UDID> <Debug|Release>
#     アプリを simulator 向けにビルドして入れる。Release は配布と同じ最適化 (-O) で、開発者メニューを使うために DEBUG の条件だけを足す。
#     冪等: 同じ構成のビルドは差分だけをビルドし、入れ直すと前のアプリを置き換える (写真ライブラリとアプリのデータは残る)
set -euo pipefail

work_directory=$2
simulator_udid=$3
repository_root=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$work_directory"

case "$1" in
photos)
  photo_limit=${4:-0}
  python3 "$repository_root/scripts/face-measurement/download-dataset.py" "$repository_root/scripts/face-measurement/dataset.json" "$work_directory/images"
  # 実行ごとに新しいディレクトリに選び直す (前の実行で選んだ・日時を書き換えた写しを混ぜないため)
  run_directory=$(mktemp -d "$work_directory/run.XXXXXX")
  selected_directory="$run_directory/selected"
  dated_directory="$run_directory/dated"
  mkdir -p "$selected_directory" "$dated_directory"
  # 上限がある時は、名前の順の先頭から選ぶ (動くかを少ない枚数で先に確かめるため)
  find "$work_directory/images" -maxdepth 1 -type f -name '*.jpg' | sort | { if [ "$photo_limit" -gt 0 ]; then head -n "$photo_limit"; else cat; fi; } | while read -r photo; do
    cp "$photo" "$selected_directory/"
  done
  swift "$repository_root/scripts/people-page-measurement/set-photo-dates.swift" "$selected_directory" "$dated_directory"
  # 100: simctl addmedia に一度に渡す枚数。817 枚を一度に渡すと引数が長くなりすぎるのを避ける見当で、測ってはいない
  find "$dated_directory" -type f -name '*.jpg' | sort | xargs -n 100 xcrun simctl addmedia "$simulator_udid"
  echo "added $(find "$dated_directory" -type f -name '*.jpg' | wc -l | tr -d ' ') photos"
  ;;
app)
  configuration=$4
  derived_data="$work_directory/DerivedData-$configuration"
  xcodebuild -project "$repository_root/SyashinDeFurikaeru.xcodeproj" -scheme SyashinDeFurikaeru -configuration "$configuration" \
    -derivedDataPath "$derived_data" -destination "id=$simulator_udid" CODE_SIGNING_ALLOWED=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG build >"$work_directory/build-$configuration.log" 2>&1
  xcrun simctl install "$simulator_udid" "$derived_data/Build/Products/$configuration-iphonesimulator/SyashinDeFurikaeru.app"
  echo "installed $configuration"
  ;;
*)
  echo "usage: prepare-simulator.sh photos|app ..." >&2
  exit 1
  ;;
esac
