#!/usr/bin/env python3
"""顔の束ね方を測る写真の組 (dataset.json) を、Wikimedia Commons の人ごとのカテゴリから作る。

写真そのものは取得せず、ファイルの名前・ライセンス・SHA-1 だけを書く (大きさは短い辺で写真を選ぶのに使い、書かない) (取得は download-dataset.py)。
人の正解は「その人のカテゴリに入っている写真」とする。顔の数や写っている人は確かめていないため、
測る側 (harness) は顔が 1 つだけ見つかった写真の顔だけにその人の名前を付け、2 つ以上の写真の顔は名前の無い顔として扱う。

使い方: build-dataset.py <出力の dataset.json>
冪等: Commons のカテゴリの中身が同じなら同じ dataset.json を書く (ファイルの選び方は名前の SHA-1 の順で、乱数を使わない)。
"""

import hashlib
import json
import sys
import time
import urllib.parse
import urllib.request

API = "https://commons.wikimedia.org/w/api.php"
# Wikimedia の User-Agent の決まり (https://meta.wikimedia.org/wiki/User-Agent_policy) に合わせ、問い合わせ先をリポジトリの URL にする
USER_AGENT = "syashin-de-furikaeru-face-measurement/1.0 (https://github.com/bannzai/syashin-de-furikaeru)"
# 再配布の条件が明らかなライセンスだけを使う (Commons の extmetadata の LicenseShortName の先頭)
ALLOWED_LICENSE_PREFIXES = ("CC BY", "CC-BY", "CC0", "Public domain", "PD")
# 600: 長辺 1024 の縮小を取った時に顔が小さくなりすぎない、元の写真の短い辺の下限の見当
MINIMUM_SHORT_EDGE = 600

# 人と、その人の写真を何枚まで使うか。
# 0.40 を決めた issue #47 の写真の組 (米国の政治家と、その後の確認に使った 22 人) は入れない (決めた時の組で測ると良く見えるため)。
# 枚数は普段の写真ライブラリに近づけるため人ごとに変える (よく一緒にいる少数の人と、たまに写る多くの人)。
PEOPLE = {
    # よく写る人 (40 枚)
    "Novak Djokovic": 40,
    "Taylor Swift": 40,
    "Ichiro Suzuki": 40,
    "Cristiano Ronaldo": 40,
    "Malala Yousafzai": 40,
    "Jackie Chan": 40,
    # 時々写る人 (15 枚)
    "Rafael Nadal": 15,
    "Roger Federer": 15,
    "Naomi Osaka": 15,
    "Kylian Mbappé": 15,
    "Mohamed Salah": 15,
    "Son Heung-min": 15,
    "Usain Bolt": 15,
    "Simone Biles": 15,
    "Yuzuru Hanyu": 15,
    "Hayao Miyazaki": 15,
    "Beyoncé": 15,
    "Rihanna": 15,
    "Ed Sheeran": 15,
    "Lady Gaga": 15,
    "Emma Watson": 15,
    "Leonardo DiCaprio": 15,
    "Scarlett Johansson": 15,
    "Penélope Cruz": 15,
    "Jennifer Lawrence": 15,
    "Ken Watanabe": 15,
    "Gong Li": 15,
    "Priyanka Chopra": 15,
    "Shah Rukh Khan": 15,
    "Jane Goodall": 15,
    # たまに写る人 (6 枚)
    "Lewis Hamilton": 6,
    "Sebastian Vettel": 6,
    "Neymar": 6,
    "Luka Modrić": 6,
    "Zlatan Ibrahimović": 6,
    "Andy Murray": 6,
    "Venus Williams": 6,
    "Maria Sharapova": 6,
    "Kei Nishikori": 6,
    "Mao Asada": 6,
    "Hideki Matsuyama": 6,
    "Yao Ming": 6,
    "LeBron James": 6,
    "Stephen Curry": 6,
    "Michael Phelps": 6,
    "Katie Ledecky": 6,
    "Eliud Kipchoge": 6,
    "Mo Farah": 6,
    "Björk": 6,
    "Shakira": 6,
    "Adele": 6,
    "Billie Eilish": 6,
    "Dua Lipa": 6,
    "Bruno Mars": 6,
    "Elton John": 6,
    "Paul McCartney": 6,
    "Mick Jagger": 6,
    "Bono": 6,
    "Yoko Ono": 6,
    "Ryuichi Sakamoto": 6,
    "Utada Hikaru": 6,
    "Takeshi Kitano": 6,
    "Hirokazu Kore-eda": 6,
    "Bong Joon-ho": 6,
    "Park Chan-wook": 6,
    "Zhang Yimou": 6,
    "Ang Lee": 6,
    "Steven Spielberg": 6,
    "Martin Scorsese": 6,
    "Quentin Tarantino": 6,
    "Greta Gerwig": 6,
    "Meryl Streep": 6,
    "Nicole Kidman": 6,
    "Cate Blanchett": 6,
    "Natalie Portman": 6,
    "Anne Hathaway": 6,
    "Brad Pitt": 6,
    "George Clooney": 6,
    "Johnny Depp": 6,
    "Morgan Freeman": 6,
    "Denzel Washington": 6,
    "Samuel L. Jackson": 6,
    "Will Smith": 6,
    "Hugh Jackman": 6,
    "Daniel Radcliffe": 6,
    "Rupert Grint": 6,
    "Benedict Cumberbatch": 6,
    "Idris Elba": 6,
    "Chiwetel Ejiofor": 6,
    "Lupita Nyong'o": 6,
    "Salma Hayek": 6,
    "Gael García Bernal": 6,
    "Diego Luna": 6,
    "Antonio Banderas": 6,
    "Javier Bardem": 6,
    "Juliette Binoche": 6,
    "Marion Cotillard": 6,
    "Audrey Tautou": 6,
    "Mads Mikkelsen": 6,
    "Alicia Vikander": 6,
    "Michelle Yeoh": 6,
    "Tony Leung Chiu-wai": 6,
    "Maggie Cheung": 6,
    "Zhang Ziyi": 6,
    "Fan Bingbing": 6,
    "Aishwarya Rai Bachchan": 6,
    "Amitabh Bachchan": 6,
    "Aamir Khan": 6,
    "Deepika Padukone": 6,
    "Rinko Kikuchi": 6,
    "Hiroyuki Sanada": 6,
    "Tim Berners-Lee": 6,
    "Linus Torvalds": 6,
    "Steve Wozniak": 6,
    "Sundar Pichai": 6,
    "Satya Nadella": 6,
    "Jensen Huang": 6,
    "Marie Kondo": 6,
    "Neil deGrasse Tyson": 6,
    "Stephen Hawking": 6,
    "Jacques Rogge": 6,
    "Thomas Bach": 6,
}


def api(params):
    """Commons の API を呼んで JSON を返す。負荷を避けるため呼ぶ前に 1 秒待つ"""
    time.sleep(1)
    # maxlag 5: Wikimedia の API の決まり (https://www.mediawiki.org/wiki/Manual:Maxlag_parameter) が勧める値。timeout 60: 混んだ時の応答の遅れを待つ見当
    with urllib.request.urlopen(
        urllib.request.Request(API + "?" + urllib.parse.urlencode({**params, "format": "json", "formatversion": "2", "maxlag": "5"}), headers={"User-Agent": USER_AGENT}), timeout=60
    ) as response:
        return json.load(response)


def category_files(category):
    """category の中の写真 (jpg) のファイル名と、1 段下のカテゴリの中の写真のファイル名"""
    titles = []
    subcategories = []
    # 500: ボットの権限の無い利用者が 1 回の問い合わせで取れる上限 (MediaWiki の list=categorymembers の cmlimit)。残りは continue で取る
    params = {"action": "query", "list": "categorymembers", "cmtitle": category, "cmtype": "file|subcat", "cmlimit": "500"}
    while True:
        result = api(params)
        for member in result["query"]["categorymembers"]:
            if member["ns"] == 14:
                subcategories.append(member["title"])
            elif member["title"].lower().endswith((".jpg", ".jpeg")):
                titles.append(member["title"])
        if "continue" not in result:
            break
        params = {**params, **result["continue"]}
    # 30: 年ごと・行事ごとの下のカテゴリが多い人でも、問い合わせの数 (1 秒に 1 回) を抑える見当
    for subcategory in subcategories[:30]:
        # 100: 下のカテゴリ 1 つから取る数。1 人に要る枚数 (PEOPLE の値。多くて 40) の 2 倍以上、1 つの行事の写真に偏らない見当
        result = api({"action": "query", "list": "categorymembers", "cmtitle": subcategory, "cmtype": "file", "cmlimit": "100"})
        titles += [member["title"] for member in result["query"]["categorymembers"] if member["title"].lower().endswith((".jpg", ".jpeg"))]
    return sorted(set(titles))


def file_infos(titles):
    """titles のファイルのライセンス・大きさ・SHA-1"""
    infos = {}
    for start in range(0, len(titles), 50):
        result = api({"action": "query", "prop": "imageinfo", "iiprop": "size|sha1|extmetadata", "iiextmetadatafilter": "LicenseShortName", "titles": "|".join(titles[start : start + 50])})
        for page in result["query"]["pages"]:
            if "imageinfo" not in page:
                continue
            info = page["imageinfo"][0]
            infos[page["title"]] = {"license": info.get("extmetadata", {}).get("LicenseShortName", {}).get("value", ""), "width": info["width"], "height": info["height"], "sha1": info["sha1"]}
    return infos


def main():
    people = []
    for name, count in PEOPLE.items():
        titles = category_files("Category:" + name)
        # 名前の SHA-1 の順に並べ、年ごとのカテゴリに偏らずに毎回同じものを選ぶ
        titles.sort(key=lambda title: hashlib.sha1(title.encode()).hexdigest())
        # count * 4: ライセンスと大きさで外れる写真を見込んで、欲しい枚数の 4 倍まで調べる (外れた写真の割合を測ってはいない見当)
        infos = file_infos(titles[: count * 4])
        files = []
        for title in titles[: count * 4]:
            info = infos.get(title)
            if not info or not info["license"].startswith(ALLOWED_LICENSE_PREFIXES) or min(info["width"], info["height"]) < MINIMUM_SHORT_EDGE:
                continue
            files.append({"title": title, "license": info["license"], "sha1": info["sha1"]})
            if len(files) == count:
                break
        print(f"{name}: {len(files)} / {count} ({len(titles)} files in category)", file=sys.stderr)
        # 3: アプリが人として数える最少の枚数 (RecapTuning の minimumPersonPhotoCount の既定) より少ない人は、測っても人のページに出ないため
        if len(files) >= 3:
            people.append({"name": name, "files": files})
    with open(sys.argv[1], "w") as output:
        json.dump({"source": "Wikimedia Commons (https://commons.wikimedia.org/)", "people": people}, output, ensure_ascii=False, indent=1)
        output.write("\n")


if __name__ == "__main__":
    main()
