"""Natural Earth の陸地の形 (GeoJSON) を、行った場所のページの地図に描くためにアプリに同梱する形 (SyashinDeFurikaeru/Maps/natural-earth-land-10m.bin) に変換する。

出どころ・ライセンス・確かめた sha256 は assets/CREDITS.md「地図の陸地の形」が正。
出力の形は、陸地の輪 (Polygon の外周と穴) ごとに、点の数 (UInt32) と、点ごとの経度・緯度 (Int16。1/100 度) を並べたもの (どれもリトルエンディアン)。
1/100 度に丸めて、続けて同じ値になった点は 1 つにする。読む側は SyashinDeFurikaeru/Recap/RecapPlacesMap.swift の landRings(fileData:)。
動かした版: Python 3.13 (標準のライブラリだけを使う)。

使い方: python3 -I convert-natural-earth-land.py <GeoJSON のパス> <出力のパス> [<確かめる sha256>]
"""

import hashlib
import json
import struct
import sys

# 配布元 (https://github.com/nvkelso/natural-earth-vector の v5.1.2 の geojson/ne_10m_land.geojson) から 2026-12-12 に取った値。違うファイルを変換しないために確かめる
GEOJSON_SHA256 = "1ac90796408bc6ad6911d69448485d3c4dbf2190370080368a09976e1c9f7416"


def quantized_ring(ring: list) -> list:
    """ring の点 ([経度, 緯度] の並び) を 1/100 度の整数に丸め、続けて同じ値になった点を 1 つにした並びを返す"""
    points = []
    for longitude, latitude in ring:
        point = (round(longitude * 100), round(latitude * 100))
        if not points or points[-1] != point:
            points.append(point)
    return points


def rings(geojson: dict) -> list:
    """geojson (FeatureCollection) の Polygon と MultiPolygon の輪を、丸めた点の並びにして返す。点が 3 つ未満になった輪 (面にならない) は入れない"""
    result = []
    for feature in geojson["features"]:
        geometry = feature["geometry"]
        for polygon in geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]:
            for ring in polygon:
                points = quantized_ring(ring)
                if len(points) >= 3:
                    result.append(points)
    return result


def encoded(ring_list: list) -> bytes:
    """ring_list を出力の形のバイト列にする"""
    encoded_rings = bytearray()
    for points in ring_list:
        encoded_rings += struct.pack("<I", len(points))
        for longitude, latitude in points:
            encoded_rings += struct.pack("<hh", longitude, latitude)
    return bytes(encoded_rings)


def main(geojson_path: str, output_path: str, expected_sha256: str) -> None:
    """geojson_path の GeoJSON を変換して output_path に書く。sha256 が expected_sha256 と違う時は書かずに止める"""
    with open(geojson_path, "rb") as file:
        raw = file.read()
    digest = hashlib.sha256(raw).hexdigest()
    if digest != expected_sha256:
        sys.exit(f"sha256 が違う: {digest}")
    with open(output_path, "wb") as file:
        file.write(encoded(rings(json.loads(raw))))


if __name__ == "__main__":
    if len(sys.argv) not in (3, 4):
        sys.exit("使い方: python3 -I convert-natural-earth-land.py <GeoJSON のパス> <出力のパス> [<確かめる sha256>]")
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else GEOJSON_SHA256)
