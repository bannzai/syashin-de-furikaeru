#!/usr/bin/env bash
# 一緒に写った人のページの顔の束ね方を測るコマンドを、アプリと同じソースでビルドして実行する。
# GitHub Actions の macOS の runner (.github/workflows/face-measurement.yml) で動かし、開発マシンでは動かさない。
#
# 使い方: run.sh <作業のディレクトリ> [face-measurement に渡す引数...]
#   <作業のディレクトリ>/images に download-dataset.py が取った写真がある前提。
#   結果 (測った数字だけ) は <作業のディレクトリ>/results/summary.json と summary.md に書く
# 冪等: ビルドの出力と結果は毎回書き直す
set -euo pipefail

work_directory=$1
shift
repository_root=$(cd "$(dirname "$0")/../.." && pwd)
build_directory="$work_directory/build"
mkdir -p "$build_directory" "$work_directory/results"

xcrun coremlcompiler compile "$repository_root/SyashinDeFurikaeru/Models/SFace.mlpackage" "$build_directory" >/dev/null

# アプリのターゲットの設定 (SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor・SWIFT_APPROACHABLE_CONCURRENCY = YES・SWIFT_VERSION = 6.0) に合わせてビルドする
recap="$repository_root/SyashinDeFurikaeru/Recap"
xcrun swiftc -O -swift-version 6 \
  -default-isolation MainActor \
  -enable-upcoming-feature NonisolatedNonsendingByDefault \
  -enable-upcoming-feature InferIsolatedConformances \
  -o "$build_directory/face-measurement" \
  "$recap/FaceRecognition.swift" \
  "$recap/RecapPeople.swift" \
  "$recap/CandidateSelection.swift" \
  "$recap/PhotoContentScan.swift" \
  "$recap/RecapTuning.swift" \
  "$recap/RecapPlaces.swift" \
  "$recap/RecapTiming.swift" \
  "$recap/PhotoFacesStore.swift" \
  "$repository_root/scripts/face-measurement/Stubs.swift" \
  "$repository_root/scripts/face-measurement/main.swift"

"$build_directory/face-measurement" \
  "$work_directory/images" \
  "$repository_root/scripts/face-measurement/dataset.json" \
  "$build_directory/SFace.mlmodelc" \
  "$work_directory/results" \
  "$@"
