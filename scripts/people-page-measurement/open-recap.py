"""写真ライブラリに約 20,000 枚を入れた simulator で、アプリを起動してすぐ「振り返りを見る」を押し、人のページの番が来た時の画面を撮る (issue #110)。

使い方: python3 open-recap.py <simulator の UDID> <WebDriverAgent の URL> <結果を書くディレクトリ>
アプリは入れておき、写真へのアクセスを許可しておく。WebDriverAgent は画面の文字を読むことと「振り返りを見る」を押すことにだけ使う。
書くのは、人のページの画面 (people-page-turn-<番号>.png) と、起動してからの秒数と人のページの文字 (people-page-turn.json) だけ。
ほかのページには写真ライブラリの写真が出るため撮らない。撮る前と後の両方で人のページが出ている時の画面だけを残し、人のページに顔の切り抜きが出ないビルド (workflow が切り抜きを外す) で使う。
冪等: 実行するたびにアプリを止めて起動し直す。アプリが保存した顔の結果は消さないため、初めて開いた時を見る時は、アプリを入れ直してから実行する
"""

import json
import pathlib
import re
import subprocess
import sys
import time
import urllib.request

BUNDLE_IDENTIFIER = "com.bannzai.syashin-de-furikaeru"
# 人のページの上の行 (ページの番号とページの名前。RecapPlayerView と PeoplePage.pageName の英語) の形
PEOPLE_PAGE_NAME = re.compile(r"\b\d\d People\b")
# 人ごとの枚数の文字 (PeoplePage の英語) の形
PHOTO_COUNT = re.compile(r"^([\d,]+) photos?$")
# 90: 起動 (数秒)・振り返りを開く (5 秒ほど)・人のページまでの 3 ページ (5.6 秒ずつ) と人のページの間を、遅い runner でも過ぎる見当の秒数
TIMEOUT_SECONDS = 90


def request(base_url: str, method: str, path: str, body: dict | None = None) -> dict:
    """WebDriverAgent に method で path を頼み、返った JSON を返す"""
    with urllib.request.urlopen(
        urllib.request.Request(
            base_url + path,
            method=method,
            data=None if body is None else json.dumps(body).encode(),
            headers={"Content-Type": "application/json"},
        ),
        # 60: 写真の多い画面の文字を読むのに数十秒かかっても待つ見当
        timeout=60,
    ) as response:
        return json.load(response)


def screen_labels(base_url: str) -> list[str]:
    """今の画面にある文字を、画面の部品の順に返す"""
    labels: list[str] = []

    def collect(element: dict) -> None:
        """element とその中の部品の文字を labels に足す"""
        if element.get("label"):
            labels.append(element["label"])
        for child in element.get("children") or []:
            collect(child)

    collect(request(base_url, "GET", "/source?format=json")["value"])
    return labels


def main() -> int:
    """アプリを起動して振り返りを開き、人のページの画面と文字を書く。人のページに 1 人も出なかった時と、人のページを見つけられなかった時は 1 を返す"""
    udid, base_url, output_path = sys.argv[1:4]
    output = pathlib.Path(output_path)
    output.mkdir(parents=True, exist_ok=True)
    subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE_IDENTIFIER], check=False)
    # 写真の多いアプリが動き出した後では WebDriverAgent の準備が 60 秒で終わらないことがあったため (run 49146652743)、アプリを起動する前に済ませる
    session = request(base_url, "POST", "/session", {"capabilities": {"alwaysMatch": {}}})["value"]["sessionId"]
    # 動き続ける画面 (振り返りは毎コマ描き直す) が止まるのを待たずに、文字を読む・押すため
    request(base_url, "POST", f"/session/{session}/appium/settings", {"settings": {"waitForIdleTimeout": 0, "animationCoolOffTimeout": 0}})
    launched_at = time.monotonic()
    subprocess.run(["xcrun", "simctl", "launch", udid, BUNDLE_IDENTIFIER, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"], check=True)
    pressed_seconds = None
    frames = []
    while time.monotonic() - launched_at < TIMEOUT_SECONDS:
        if pressed_seconds is None:
            found = request(base_url, "POST", f"/session/{session}/elements", {"using": "accessibility id", "value": "open_recap"})["value"]
            if found:
                request(base_url, "POST", f"/session/{session}/element/{next(iter(found[0].values()))}/click", {})
                pressed_seconds = time.monotonic() - launched_at
                print(f"「振り返りを見る」を押した: 起動から {pressed_seconds:.1f} 秒")
            continue
        if not any(PEOPLE_PAGE_NAME.search(label) for label in screen_labels(base_url)):
            if frames:
                break
            continue
        image = output / f"people-page-turn-{len(frames) + 1}.png"
        subprocess.run(["xcrun", "simctl", "io", udid, "screenshot", str(image)], check=True)
        seconds = time.monotonic() - launched_at
        after = screen_labels(base_url)
        if not any(PEOPLE_PAGE_NAME.search(label) for label in after):
            # 撮る間に次のページへ進んだ画面には写真が写っているかもしれないため残さない
            image.unlink()
            break
        frames.append(
            {
                "image": image.name,
                "secondsSinceLaunch": round(seconds, 1),
                "photoCounts": [int(match[1].replace(",", "")) for label in after if (match := PHOTO_COUNT.match(label))],
            }
        )
        print(frames[-1])
    (output / "people-page-turn.json").write_text(json.dumps({"pressedSecondsSinceLaunch": pressed_seconds, "frames": frames}, indent=2) + "\n")
    if not frames:
        print("人のページを見つけられなかった。最後の画面の文字:", screen_labels(base_url), file=sys.stderr)
        return 1
    return 0 if any(frame["photoCounts"] for frame in frames) else 1


if __name__ == "__main__":
    sys.exit(main())
