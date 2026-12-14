"""写真ライブラリに約 20,000 枚を入れた simulator で、アプリを起動してすぐ「振り返りを見る」を押し、人のページの番が来た時の画面を残す (issue #110)。

使い方: python3 open-recap.py <simulator の UDID> <WebDriverAgent の URL> <アプリ (.app) のパス> <people-page-frames のパス> <録画のパス> <結果を書くディレクトリ>
WebDriverAgent は、ボタンの場所を調べることと、その場所を押すことにだけ使う
(画面の部品を読む頼みは、写真が 20,000 枚ある時は 1 回に何秒もかかり、5.6 秒しか出ていない人のページを読み逃すため)。
画面は起動の前から録画する (画面を 1 枚ずつ撮ると 60 秒に 4 枚しか撮れず、人のページの番を逃したため。run 49173542996)。
結果のディレクトリに書くのは、人のページのコマ (people-page-turn-<番号>.png) と、起動してからの秒数 (people-page-turn.json) だけ。
ほかのページには写真ライブラリの写真が出るため、録画は runner の中に置いたままにする。人のページに顔の切り抜きが出ないビルド (workflow が切り抜きを外す) で使う。
人が出ているかは、残したコマを人が見て確かめる。
冪等: 実行するたびにアプリを入れ直し、保存した顔の結果が無い (初めて開いた) 状態から始める
"""

# 型の書き方 (dict | None) を、macOS に入っている Python 3.9 でも読めるようにするため
from __future__ import annotations

import json
import pathlib
import signal
import subprocess
import sys
import time
import urllib.request

BUNDLE_IDENTIFIER = "com.bannzai.syashin-de-furikaeru"
# 90: 押してから人のページが終わるまで (開く 5 秒ほどと、5.6 秒ずつの 4 ページ) の 3 倍ほど。遅い runner で開くのが遅れても過ぎる見当
CAPTURE_SECONDS = 90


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


def start_recording(udid: str, video_path: str) -> tuple[subprocess.Popen, float]:
    """simulator の画面の録画を video_path に始め、録画のプロセスと、録画が始まった時刻 (time.monotonic) を返す。始まる前に終わった時は SystemExit"""
    recording = subprocess.Popen(
        ["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force", video_path], stderr=subprocess.PIPE, text=True
    )
    # 最初のコマを録ると標準エラー出力に「Recording started」と書く (xcrun simctl io help)
    for line in recording.stderr:
        if "Recording started" in line:
            return recording, time.monotonic()
        print(line, end="")
    raise SystemExit("録画が始まらない")


def main() -> int:
    """アプリを起動して振り返りを開き、人のページのコマと秒数を書く。人のページを見つけられなかった時は 1 を返す"""
    udid, base_url, app_path, people_page_frames, video_path, output_path = sys.argv[1:7]
    output = pathlib.Path(output_path)
    output.mkdir(parents=True, exist_ok=True)
    # 写真の多いアプリが動き出した後では WebDriverAgent の準備が 60 秒で終わらないことがあったため (run 49146652743)、アプリを起動する前に済ませる
    session = request(base_url, "POST", "/session", {"capabilities": {"alwaysMatch": {}}})["value"]["sessionId"]
    # 動き続ける画面が止まるのを待たずに、ボタンを探して押すため
    request(base_url, "POST", f"/session/{session}/appium/settings", {"settings": {"waitForIdleTimeout": 0, "animationCoolOffTimeout": 0}})
    # ボタンを探す頼みだけで 10 秒以上かかることがあるため (run 49161059047 では起動から押すまで 17.6 秒)、1 度目の起動で場所を調べ、測る 2 度目の起動では場所だけを押す
    reinstall_and_launch(udid, app_path)
    x, y = open_button_center(base_url, session)
    recording, recording_started_at = start_recording(udid, video_path)
    launched_at = reinstall_and_launch(udid, app_path)
    # 3: 起動した画面が出て、ボタンが弾んで現れる動きが終わるまでの見当
    time.sleep(3)
    request(base_url, "POST", f"/session/{session}/wda/tap", {"x": x, "y": y})
    pressed_at = time.monotonic()
    print(f"「振り返りを見る」を押した: 起動から {pressed_at - launched_at:.1f} 秒")
    time.sleep(CAPTURE_SECONDS)
    # Ctrl-C と同じ合図で、録画のファイルが閉じられる (xcrun simctl io help)
    recording.send_signal(signal.SIGINT)
    # 120: 混んだ runner でも録画のファイルを閉じ終わる見当
    recording.wait(timeout=120)
    # 顔を調べ続けるアプリに CPU を取られずに、コマを取り出すため
    subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE_IDENTIFIER], check=True)
    # 前の回が書いたコマのうち、今回の回が書かない番号のものが残って混ざらないよう、コマを書く前に消す (ほかの測った結果のファイルは残す)
    for stale in output.glob("people-page-turn-*.png"):
        stale.unlink()
    frames = [
        {"image": frame["image"], "secondsSinceLaunch": round(frame["seconds"] - (launched_at - recording_started_at), 1)}
        for frame in map(json.loads, subprocess.run([people_page_frames, video_path, str(output)], check=True, stdout=subprocess.PIPE, text=True).stdout.splitlines())
    ]
    (output / "people-page-turn.json").write_text(json.dumps({"pressedSecondsSinceLaunch": round(pressed_at - launched_at, 1), "frames": frames}, indent=2) + "\n")
    return 0 if frames else 1


if __name__ == "__main__":
    sys.exit(main())
