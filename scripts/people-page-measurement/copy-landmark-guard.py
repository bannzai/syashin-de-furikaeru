"""このブランチの sfaceInput にある、壊れた目鼻の点を外す行を、直す前のアプリの sfaceInput に写す。

使い方: python3 copy-landmark-guard.py <このブランチの FaceRecognition.swift> <直す前の FaceRecognition.swift>
直す前のアプリは、simulator の Vision が返す壊れた目鼻の点で落ち、最後まで測れないため (run 49146652743)、測る workflow が runner の中のソースにだけ使う。
写す所が 1 か所に決まらない時は、何も書かずに 1 で終わる。冪等: 既に外す行があるソースは変えない
"""

import pathlib
import re
import sys

# sfaceInput の中の、写る先を作る変数の前の行
INPUT_LINE = "    var input = [Float](repeating: 0, count: 3 * side * side)\n"

guards = re.findall(r"    guard\n        \[\(0, 0\).*?    else \{ return nil \}\n", pathlib.Path(sys.argv[1]).read_text(), flags=re.DOTALL)
before_path = pathlib.Path(sys.argv[2])
before = before_path.read_text()
if len(guards) != 1 or before.count(INPUT_LINE) != 1:
    sys.exit(f"写す所が 1 か所に決まらない: {sys.argv[1]}, {before_path}")
if guards[0] not in before:
    before_path.write_text(before.replace(INPUT_LINE, guards[0] + INPUT_LINE))
