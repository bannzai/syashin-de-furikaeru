"""写真ライブラリに約 20,000 枚を入れた simulator で、アプリを起動してすぐ「振り返りを見る」を押し、人のページの番が来た時の画面を撮る (issue #110)。

使い方: python3 open-recap.py <simulator の UDID> <WebDriverAgent の URL> <アプリ (.app) のパス> <read-screen-texts のパス> <途中の画面を置くディレクトリ> <結果を書くディレクトリ>
WebDriverAgent は、ボタンの場所を調べることと、その場所を押すことにだけ使う。振り返りを開いた後は使わない
(画面の部品を読む頼みは、写真が 20,000 枚ある時は 1 回に何秒もかかり、5.6 秒しか出ていない人のページを読み逃すため)。
振り返りを開いた後は画面を撮り続け、撮り終えてから文字を読んで人のページを見分ける。
結果のディレクトリに書くのは、人のページの画面 (people-page-turn-<番号>.png) と、起動してからの秒数と人のページの文字 (people-page-turn.json) だけ。
ほかのページには写真ライブラリの写真が出るため、途中の画面のディレクトリ (runner の中) に置いたままにする。ページの変わり目の画面を残さないため、前と後の画面も人のページの時だけ残す。
人のページに顔の切り抜きが出ないビルド (workflow が切り抜きを外す) で使う。
冪等: 実行するたびにアプリを入れ直し、保存した顔の結果が無い (初めて開いた) 状態から始める
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys
import time
import urllib.request

BUNDLE_IDENTIFIER = "com.bannzai.syashin-de-furikaeru"
# 人のページの小さい見出し (PeoplePage の英語。1 人も決まっていない時も同じ)。上の行のページの名前 (People) は字が小さく、写真に写った文字とも重なり得るため使わない
PEOPLE_PAGE_HEADING = "With these people"
# 人ごとの枚数の文字 (PeoplePage の英語) の形
PHOTO_COUNT = re.compile(r"\b([\d,]+) photos?\b")
# 60: 押してから人のページが終わるまで (開く 5 秒ほどと、5.6 秒ずつの 4 ページ) の 2 倍ほど。遅い runner で開くのが遅れても過ぎる見当
CAPTURE_SECONDS = 60


def request(base_url: str, method: str, path: str, body: dict | None = None) -> dict:
    """WebDriverAgent に method で path を頼み、返った JSON を返す"""
    with urllib.request.urlopen(
        urllib.request.Request(
            base_url + path,
            method=method,
            data=None if body is None else json.dumps(body).encode(),
            headers={"Content-Type": "application/json"},
        ),
        # 60: 写真の多いアプリの画面の部品を読むのに数十秒かかっても待つ見当
        timeout=60,
    ) as response:
        return json.load(response)


def reinstall_and_launch(udid: str, app_path: str) -> float:
    """アプリを消して入れ直し、写真へのアクセスを許可してから英語で起動し、起動した時刻 (time.monotonic) を返す"""
    subprocess.run(["xcrun", "simctl", "uninstall", udid, BUNDLE_IDENTIFIER], check=True)
    subprocess.run(["xcrun", "simctl", "install", udid, app_path], check=True)
    subprocess.run(["xcrun", "simctl", "privacy", udid, "grant", "photos", BUNDLE_IDENTIFIER], check=True)
    launched_at = time.monotonic()
    subprocess.run(["xcrun", "simctl", "launch", udid, BUNDLE_IDENTIFIER, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"], check=True)
    return launched_at


def open_button_center(base_url: str, session: str) -> tuple[float, float]:
    """今の画面の「振り返りを見る」の中心の座標 (ポイント) を返す。30 回探しても無い時は SystemExit"""
    for _ in range(30):
        found = request(base_url, "POST", f"/session/{session}/elements", {"using": "accessibility id", "value": "open_recap"})["value"]
        if found:
            rect = request(base_url, "GET", f"/session/{session}/element/{next(iter(found[0].values()))}/rect")["value"]
            return rect["x"] + rect["width"] / 2, rect["y"] + rect["height"] / 2
        # 1: 起動の途中の画面に続けて頼まないための見当。1 回の頼みに数秒かかるため、間は短くてよい
        time.sleep(1)
    raise SystemExit("「振り返りを見る」が見つからない")


def main() -> int:
    """アプリを起動して振り返りを開き、人のページの画面と文字を書く。人のページに 1 人も出なかった時と、人のページを見つけられなかった時は 1 を返す"""
    udid, base_url, app_path, read_screen_texts, frames_path, output_path = sys.argv[1:7]
    frames_directory = pathlib.Path(frames_path)
    output = pathlib.Path(output_path)
    frames_directory.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    # 写真の多いアプリが動き出した後では WebDriverAgent の準備が 60 秒で終わらないことがあったため (run 49146652743)、アプリを起動する前に済ませる
    session = request(base_url, "POST", "/session", {"capabilities": {"alwaysMatch": {}}})["value"]["sessionId"]
    # 動き続ける画面が止まるのを待たずに、ボタンを探して押すため
    request(base_url, "POST", f"/session/{session}/appium/settings", {"settings": {"waitForIdleTimeout": 0, "animationCoolOffTimeout": 0}})
    # ボタンを探す頼みだけで 10 秒以上かかることがあるため (run 49161059047 では起動から押すまで 17.6 秒)、1 度目の起動で場所を調べ、測る 2 度目の起動では場所だけを押す
    reinstall_and_launch(udid, app_path)
    x, y = open_button_center(base_url, session)
    launched_at = reinstall_and_launch(udid, app_path)
    # 3: 起動した画面が出て、ボタンが弾んで現れる動きが終わるまでの見当
    time.sleep(3)
    request(base_url, "POST", f"/session/{session}/wda/tap", {"x": x, "y": y})
    pressed_at = time.monotonic()
    print(f"「振り返りを見る」を押した: 起動から {pressed_at - launched_at:.1f} 秒")
    captured: list[tuple[pathlib.Path, float]] = []
    while time.monotonic() - pressed_at < CAPTURE_SECONDS:
        image = frames_directory / f"{len(captured):04d}.png"
        seconds = time.monotonic() - launched_at
        subprocess.run(["xcrun", "simctl", "io", udid, "screenshot", str(image)], check=True, capture_output=True)
        captured.append((image, seconds))
    texts = [
        json.loads(line)["texts"]
        for line in subprocess.run([read_screen_texts, *(str(image) for image, _ in captured)], check=True, capture_output=True, text=True).stdout.splitlines()
    ]
    is_people_page = [any(PEOPLE_PAGE_HEADING in text for text in frame_texts) for frame_texts in texts]
    for (image, seconds), frame_texts in zip(captured, texts, strict=True):
        # 人のページを見つけられなかった時に、どのページまで進んだかを知るため、上の 3 行だけを書く
        print(f"{image.name} {seconds:.1f} {frame_texts[:3]}")
    frames = []
    for index in range(1, len(captured) - 1):
        if not all(is_people_page[index - 1 : index + 2]):
            continue
        image = f"people-page-turn-{len(frames) + 1}.png"
        shutil.copyfile(captured[index][0], output / image)
        frames.append(
            {
                "image": image,
                "secondsSinceLaunch": round(captured[index][1], 1),
                "photoCounts": [int(count.replace(",", "")) for text in texts[index] for count in PHOTO_COUNT.findall(text)],
            }
        )
    (output / "people-page-turn.json").write_text(json.dumps({"pressedSecondsSinceLaunch": round(pressed_at - launched_at, 1), "frames": frames}, indent=2) + "\n")
    return 0 if any(frame["photoCounts"] for frame in frames) else 1


if __name__ == "__main__":
    sys.exit(main())
