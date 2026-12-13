#!/usr/bin/env python3
"""dataset.json の写真を Wikimedia Commons から幅 1024 の縮小で取得し (縦長の写真は長辺が 1024 を超える。計測のコマンドが長辺 1024 以下に縮め直す)、<出力のディレクトリ>/<人の番号>-<写真の番号>.jpg に置く。

使い方: download-dataset.py <dataset.json> <出力のディレクトリ>
冪等: 既にあるファイルは取り直さない。取得に失敗した写真は飛ばし、失敗した数を最後に出す (Commons から消えた写真で測定を止めないため)。
写真はこのディレクトリの外へ出さない (リポジトリ・PR・issue・artifact に入れない)。
"""

import json
import os
import sys
import time
import urllib.parse
import urllib.request

# build-dataset.py と同じ問い合わせ先 (Wikimedia の User-Agent の決まり)
USER_AGENT = "syashin-de-furikaeru-face-measurement/1.0 (https://github.com/bannzai/syashin-de-furikaeru)"
# 1024: アプリが顔を調べる時に写真を読む長辺 (RecapHomeView.swift の facePhotoLongEdgePixels) と同じ
THUMBNAIL_WIDTH = 1024


def main():
    with open(sys.argv[1]) as source:
        dataset = json.load(source)
    os.makedirs(sys.argv[2], exist_ok=True)
    failures = 0
    for person_index, person in enumerate(dataset["people"]):
        for file_index, file in enumerate(person["files"]):
            path = os.path.join(sys.argv[2], f"{person_index:03d}-{file_index:03d}.jpg")
            if os.path.exists(path):
                continue
            # 0.5 秒: Wikimedia の負荷を避けるため 1 枚ごとに待つ見当
            time.sleep(0.5)
            try:
                # timeout 60: 混んだ時の応答の遅れを待つ見当
                with urllib.request.urlopen(
                    urllib.request.Request(
                        "https://commons.wikimedia.org/w/index.php?title=Special:FilePath/" + urllib.parse.quote(file["title"].removeprefix("File:")) + f"&width={THUMBNAIL_WIDTH}",
                        headers={"User-Agent": USER_AGENT},
                    ),
                    timeout=60,
                ) as response:
                    data = response.read()
            except Exception as error:
                failures += 1
                print(f"failed: {person_index:03d}-{file_index:03d} {error}", file=sys.stderr)
                continue
            with open(path + ".part", "wb") as output:
                output.write(data)
            os.replace(path + ".part", path)
    print(f"failures={failures}")


if __name__ == "__main__":
    main()
