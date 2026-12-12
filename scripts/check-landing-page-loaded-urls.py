#!/usr/bin/env python3
"""紹介ページ (Jekyll でビルドした HTML と、ページが使う CSS) が開いた時に読み込む URL を一覧に出し、
ページの中を指すと言い切れない URL を読み込んでいれば exit 1 にする。
読み込む属性の一覧に無い属性 (body の background 等) と CSS の文字列 (image-set("...") 等) も、
外を指す形 (取得できるスキームか、// のように 2 つのスラッシュ・バックスラッシュで始まるもの) なら exit 1 にする。
自分たちで書いたページに、外の画像・書体・スクリプトをうっかり足したことを拾う検査で、検査を避けるように書いた入力
(インラインのスクリプトが組み立てる URL・CSS のエスケープで書いた関数名・<meta http-equiv="refresh"> 等) は対象にしない。

利用者の閲覧の情報を GitHub Pages の外へ出さないため (issue #91)。リンク (<a href>) は押した時だけ開くもので、
開いた時に読み込むものではないため数えない。

Usage: python3 scripts/check-landing-page-loaded-urls.py <HTML か CSS のファイル>...
  標準出力: 読み込む URL の一覧 (1 行に 1 つ、重複なし)
  標準エラー: ページの外の URL と、その URL があったファイル
  exit 0: ページの外の URL が無い / exit 1: ある / exit 2: 引数が無い
ファイルを読むだけで、何度実行しても同じ結果になる
"""

import re
import sys
from html.parser import HTMLParser

# 開いた時に読み込むものを指す、タグごとの属性 (HTML Living Standard の、取得を始める属性)
LOADING_ATTRIBUTES = {
    "img": {"src", "srcset"},
    "source": {"src", "srcset"},
    "script": {"src"},
    "link": {"href", "imagesrcset"},
    # srcdoc は中身の HTML をそのまま読み込むため、URL として照合して必ず落とす (ページに iframe の srcdoc は置かない)
    "iframe": {"src", "srcdoc"},
    "frame": {"src"},
    "embed": {"src"},
    "object": {"data"},
    "video": {"src", "poster"},
    "audio": {"src"},
    "track": {"src"},
    "input": {"src"},
    "image": {"href", "xlink:href"},
    "use": {"href", "xlink:href"},
    # base の href は、ページの中の相対 URL すべての向き先を変える
    "base": {"href"},
}

# CSS の url(...) と @import "..." の中の URL。引用符 (" か ' か無し) と前後の空白を許す
CSS_URL = re.compile(r"""url\(\s*(?:"([^"]*)"|'([^']*)'|([^)]*?))\s*\)""", re.IGNORECASE)
CSS_IMPORT = re.compile(r"""@import\s*(?:"([^"]*)"|'([^']*)')""", re.IGNORECASE)
# CSS のコメント。コメントは空白と同じに読まれ、@import/**/"..." のように区切りにもなるため、照合の前に空白に置き換える
CSS_COMMENT = re.compile(r"/\*.*?\*/", re.DOTALL)
# ページの中を指すと言い切れる URL: 1 つのスラッシュで始まるパスか、英数字・「.」で始まる相対パスで、
# スキームの区切り (:)・バックスラッシュ (ブラウザはスラッシュと読み、CSS ではエスケープになる)・空白を含まないもの。
# 外を指す形 (スキーム・//・/\・エスケープ) を数え上げると見逃しが残るため、ページの中の形だけを通す
SAME_SITE_URL = re.compile(r"^(?:/(?![/\\])|[A-Za-z0-9_.])[^:\\\s]*$")
# 読み込む属性の一覧に無い属性の値と CSS の文字列のうち、外を指す形。文 (alt 等) を誤って落とさないよう、
# 「Note:」のような語ではなく、ブラウザが取得に使うスキームか、スキームを省いた 2 つのスラッシュ・バックスラッシュだけを見る
LOOKS_EXTERNAL = re.compile(r"^(?:[/\\]{2}|(?:https?|ftp|wss?|data|blob|file|javascript):)", re.IGNORECASE)
# ブラウザが URL から取り除く空白と制御文字 (WHATWG URL の、前後の C0 制御文字と空白・途中のタブと改行)
URL_IGNORED_CHARACTERS = re.compile(r"[\x00-\x20]")
# CSS の文字列 ("..." と '...')。中の \" のようなエスケープを含む
CSS_STRING = re.compile(r""""((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'""", re.DOTALL)
# CSS のエスケープ (\70 のような 16 進と、\" のような 1 文字)
CSS_ESCAPE = re.compile(r"\\(?:([0-9a-fA-F]{1,6})\s?|(.))", re.DOTALL)


def css_urls(text):
    """CSS の文字列から、読み込む URL を返す"""
    return [next(group for group in match.groups() if group is not None) for pattern in (CSS_URL, CSS_IMPORT) for match in pattern.finditer(CSS_COMMENT.sub(" ", text))]


def css_strings(text):
    """CSS の文字列から、文字列 ("..." と '...') の中身をエスケープを戻して返す"""
    return [
        CSS_ESCAPE.sub(lambda escape: chr(int(escape.group(1), 16)) if escape.group(1) else escape.group(2), next(group for group in match.groups() if group is not None))
        for match in CSS_STRING.finditer(CSS_COMMENT.sub(" ", text))
    ]


def looks_external(value):
    """value が、ブラウザが外から取得する URL の形なら True を返す"""
    return bool(LOOKS_EXTERNAL.match(URL_IGNORED_CHARACTERS.sub("", value)))


def srcset_urls(value):
    """srcset の値 (「URL 幅」をカンマで並べたもの) から URL を返す"""
    return [candidate.split()[0] for candidate in value.split(",") if candidate.split()]


class LoadedURLCollector(HTMLParser):
    """HTML の中で、開いた時に読み込む URL (属性・style 属性・<style> の中) を urls に、
    それ以外の属性の値と CSS の文字列を other_values に集めるもの (リンク <a href> は押した時だけ開くため集めない)"""

    def __init__(self):
        """集めた URL (urls) とそれ以外の値 (other_values) を空にして始める"""
        super().__init__(convert_charrefs=True)
        self.urls = []
        self.other_values = []
        self.in_style = False

    def handle_starttag(self, tag, attrs):
        """開始タグの、読み込むものを指す属性と style 属性の URL を urls に足し、<style> の中に入ったかを覚える"""
        for name, value in attrs:
            if value is None:
                continue
            if name in LOADING_ATTRIBUTES.get(tag, set()):
                self.urls.extend(srcset_urls(value) if name.endswith("srcset") else [value])
            elif name == "style":
                self.urls.extend(css_urls(value))
                self.other_values.extend(css_strings(value))
            elif not (tag == "a" and name == "href"):
                self.other_values.append(value)
        self.in_style = tag == "style"

    def handle_endtag(self, tag):
        """</style> で、<style> の中から出たことを覚える"""
        if tag == "style":
            self.in_style = False

    def handle_data(self, data):
        """<style> の中の文字列なら、CSS として読んだ URL を urls に足す"""
        if self.in_style:
            self.urls.extend(css_urls(data))
            self.other_values.extend(css_strings(data))


def loaded_urls(path):
    """ファイルが読み込む URL と、それ以外の属性の値・CSS の文字列の組を返す。拡張子が .css のものは CSS、それ以外は HTML として読む"""
    with open(path, encoding="utf-8") as file:
        text = file.read()
    if path.endswith(".css"):
        return css_urls(text), css_strings(text)
    collector = LoadedURLCollector()
    collector.feed(text)
    collector.close()
    return collector.urls, collector.other_values


def main(paths):
    """paths のファイルが読み込む URL を標準出力に、ページの外の URL を標準エラーに出し、exit code を返す (値はモジュールの説明のとおり)"""
    if not paths:
        print(__doc__, file=sys.stderr)
        return 2
    collected = {path: loaded_urls(path) for path in paths}
    found = [(path, url) for path in paths for url in collected[path][0]]
    for url in sorted({url for _, url in found}):
        print(url)
    outside = [(path, url) for path, url in found if not SAME_SITE_URL.match(url)] + [
        (path, value) for path in paths for value in collected[path][1] if looks_external(value)
    ]
    for path, url in outside:
        print(f"ページの中を指すと言い切れない URL を読み込んでいる: {url} ({path})", file=sys.stderr)
    return 1 if outside else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
