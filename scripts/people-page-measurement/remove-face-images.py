"""アプリのソース (RecapHomeView.swift) の RecapSources.live から、顔を切り抜く処理を外す (人のページの丸は色で塗られる)。

使い方: python3 remove-face-images.py <RecapHomeView.swift のパス>
測る workflow が runner の中のソースにだけ使う (人のページの画面を artifact に上げる時に、公開の写真の顔を載せないため)。
外す所が 1 か所に決まらない時は、何も書かずに 1 で終わる (顔の載った画面を上げないため)。冪等でない: 外した後のソースに使うと、外す所が無いため 1 で終わる
"""

import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
# live の最後の引数 loadFaceImage のクロージャの全体 (live を閉じる行まで)
source, count = re.subn(r"loadFaceImage: \{ face in\n.*?\n        \}\n    \)\n", "loadFaceImage: { _ in nil }\n    )\n", path.read_text(), flags=re.DOTALL)
if count != 1:
    sys.exit(f"顔を切り抜く処理が 1 か所に決まらない ({count} か所): {path}")
path.write_text(source)
