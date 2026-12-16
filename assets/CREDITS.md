# 同梱した素材の出どころとライセンス

アプリに同梱した書体と、振り返りで流す曲と、行った場所のページの地図の陸地の形と、開発者メニューの見本の振り返りに使う写真の一覧。

## 書体

SIL Open Font License 1.1。ライセンスの全文は書体と同じフォルダ (`SyashinDeFurikaeru/Fonts/`) の `*-OFL.txt` で、同じフォルダのためアプリにも書体と一緒に入る。ファイルは出どころの静的な書体のファイルをそのまま置いた (名前・中身を変えていない)。クレジット表記の要否: 画面・ストアへの表記は不要 (OFL が求めるのは、書体と一緒に著作権表示とライセンスの全文を配ることで、上の `*-OFL.txt` で満たす)。

| ファイル | 書体 | 作者 | 出どころ |
| --- | --- | --- | --- |
| `SyashinDeFurikaeru/Fonts/Unbounded-Black.ttf` | Unbounded Black | The Unbounded Project Authors | https://github.com/googlefonts/unbounded/blob/f3ec43228a864a72487e41552e2140efab9884ea/fonts/ttf/Unbounded-Black.ttf |
| `SyashinDeFurikaeru/Fonts/ZenKakuGothicNew-Black.ttf` | Zen Kaku Gothic New Black | The Zen Kaku Gothic Project Authors | https://github.com/google/fonts/blob/ba225958c40ae6268a256861d80355a84b26e535/ofl/zenkakugothicnew/ZenKakuGothicNew-Black.ttf |
| `SyashinDeFurikaeru/Fonts/ZenKakuGothicNew-Medium.ttf` | Zen Kaku Gothic New Medium | The Zen Kaku Gothic Project Authors | https://github.com/google/fonts/blob/ba225958c40ae6268a256861d80355a84b26e535/ofl/zenkakugothicnew/ZenKakuGothicNew-Medium.ttf |

紹介ページ (`docs/`) でも、上の 2 つの書体を改変せずに使う。ページの外から書体を読み込まないため、同じファイルを `docs/assets/fonts/` に置き、OFL の全文 (`Unbounded-OFL.txt`・`ZenKakuGothicNew-OFL.txt`) も同じディレクトリに置く。

| ファイル | 元のファイル |
| --- | --- |
| `docs/assets/fonts/Unbounded-Black.ttf` | `SyashinDeFurikaeru/Fonts/Unbounded-Black.ttf` (同じ中身) |
| `docs/assets/fonts/ZenKakuGothicNew-Black.ttf` | `SyashinDeFurikaeru/Fonts/ZenKakuGothicNew-Black.ttf` (同じ中身) |

## 振り返りの曲

OpenGameArt で CC0 1.0 (Creative Commons Zero) と示されている曲。配布元の FLAC (44.1 kHz・ステレオ・133 秒) を、afconvert で AAC (96 kbps) の `.m4a` に再エンコードし、ファイル名を変えた (曲の長さと中身は切り貼りしていない)。どこで鳴らすかは `SyashinDeFurikaeru/RecapPlayer/RecapMusic.swift` が正。クレジット表記の要否: 不要 (CC0 は表記を求めない。下の作者は出どころの記録として書く)。

| ファイル | 曲名 | 作者 | ライセンス | 出どころ |
| --- | --- | --- | --- | --- |
| `SyashinDeFurikaeru/Music/recap-music.m4a` | Funky Disco Beats to Boogie/Woogie to | Fupi | CC0 | https://opengameart.org/content/funky-disco-beats-to-boogiewoogie-to (ファイル: https://opengameart.org/sites/default/files/funkydiscobeatstoboogieslashwoogieto.flac ) |

## 地図の陸地の形

行った場所のページの地図に描く陸地の形。Natural Earth の 1:10m の陸地 (land) を、同梱する形に変換して置いた。ライセンス: パブリックドメイン (配布元の LICENSE.md: 「All versions of Natural Earth raster + vector map data found on this website are in the public domain.」「No permission is needed to use Natural Earth. Crediting the authors is unnecessary.」。 https://github.com/nvkelso/natural-earth-vector/blob/v5.1.2/LICENSE.md 、2026-12-12 に確認)。クレジット表記の要否: 不要 (上の文のとおり。下の作者は出どころの記録として書く)。

| ファイル | データ | 作者 | ライセンス | 出どころ |
| --- | --- | --- | --- | --- |
| `SyashinDeFurikaeru/Maps/natural-earth-land-10m.bin` | Natural Earth 1:10m Physical Vectors, Land | Natural Earth (Tom Patterson, Nathaniel Vaughn Kelso ほか) | パブリックドメイン | https://github.com/nvkelso/natural-earth-vector/tree/v5.1.2/geojson (ファイル: `ne_10m_land.geojson`。タグ v5.1.2 は commit `f1890d9f152c896d250a77557a5751a93d494776`。sha256 `1ac90796408bc6ad6911d69448485d3c4dbf2190370080368a09976e1c9f7416`) |

- 変換: `scripts/convert-natural-earth-land.py` で、陸地の輪ごとに点を 1/100 度 (約 1 km) に丸め、続けて同じ値になった点を 1 つにし、面にならない輪 (点が 3 つ未満) を外した。形は変えていない。変換したファイルは 1,671,516 バイト (sha256 `9c9a84fd17bee8406009ef5201f42a49d7c6d5d86e3ccdeb7fed779e891d5ddb`)、gzip で約 1.07 MB
- 1:50m の陸地 (同じ変換で約 0.24 MB) は採らなかった。1 つの街だけの年は 2 度四方ほどの範囲を出し、1:50m は同じ変換で数えた点が 60,645 点と 1:10m (411,773 点) の約 7 分の 1 で、その範囲では海岸線が数本の線になる見込みのため (1:50m で描いた絵は見比べていない)
- 使い方: 端末の中で読んで描くだけで、端末の外と通信しない

## 見本の写真

Wikimedia Commons の写真。どれもファイルのページで CC0 1.0 (Creative Commons Zero) と示されているもの。長い辺を 1,200 ピクセルに縮め、撮影の情報 (Exif・位置情報) を外して JPEG で置いた。人の顔が主題の写真は入れていない。ファイル名は `sample-photo-<番号>-<中身>.jpg` に変えた。クレジット表記の要否: 不要 (CC0 は表記を求めない。下の作者は出どころの記録として書く)。

| ファイル | 作者 | ライセンス | 出どころ |
| --- | --- | --- | --- |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-01-mount-fuji.jpg` | Quercus acuta | CC0 | https://commons.wikimedia.org/wiki/File:View_of_Mount_Fuji_from_Lake_Ashi.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-02-fried-rice.jpg` | Ocdp | CC0 | https://commons.wikimedia.org/wiki/File:Ramen_and_Chahan_002.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-03-sushi.jpg` | Ocdp | CC0 | https://commons.wikimedia.org/wiki/File:Typical_box_of_sushi_001.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-04-tuna-bowl.jpg` | Daderot | CC0 | https://commons.wikimedia.org/wiki/File:Tekka_don,_tuna_over_sushi_rice_-_Massachusetts.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-05-cat.jpg` | Tasy Hong | CC0 | https://commons.wikimedia.org/wiki/File:Munchkin_cat_2_(cropped).jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-06-autumn-leaves.jpg` | Alpsdake | CC0 | https://commons.wikimedia.org/wiki/File:Acer_diabolicum_(autumn_leaves).jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-07-snowy-mountain-road.jpg` | Omina006 | CC0 | https://commons.wikimedia.org/wiki/File:Snowing_mountain.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-08-inukshuk-dusk.jpg` | Velatrix | CC0 | https://commons.wikimedia.org/wiki/File:Inukshuk_Sunset_Kuujjuaraapik_January.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-09-hydrangea.jpg` | Ірина Бучнєва | CC0 | https://commons.wikimedia.org/wiki/File:Hydrangea_macrophylla_flowers_1.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-10-mushrooms.jpg` | Fumikas Sagisavas | CC0 | https://commons.wikimedia.org/wiki/File:Daxinganling_snow_mountain_matsutake_mushrooms.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-11-cherry-blossoms.jpg` | On-chan | CC0 | https://commons.wikimedia.org/wiki/File:Cherry_blossom_in_Fukuokazeki_sakura_park.JPG |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-12-latte.jpg` | Petr Kratochvil | CC0 | https://commons.wikimedia.org/wiki/File:Coffee-latte_-_Petr_Kratochvil.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-13-lighthouse.jpg` | Bj.schoenmakers | CC0 | https://commons.wikimedia.org/wiki/File:Lighthouse_of_Calaburras,_Mijas,_Spain.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-14-rice-fields.jpg` | Zicheng zic | CC0 | https://commons.wikimedia.org/wiki/File:Rice_fields_of_Longxian_Village,_Fangshan,_Qingtian.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-15-sea-sunset.jpg` | Austin Neill arstyy | CC0 | https://commons.wikimedia.org/wiki/File:Sunset_reflected_in_the_sea%27s_waves_(Unsplash).jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-16-tower-lighthouse.jpg` | Anna Frodesiak | CC0 | https://commons.wikimedia.org/wiki/File:Baishamen_Lighthouse_in_2013_-_01.jpg |
| `SyashinDeFurikaeru/SamplePhotos/sample-photo-17-snow-peak.jpg` | www.Pixel.la Free Stock Photos | CC0 | https://commons.wikimedia.org/wiki/File:Cold-snow-mountains-nature_(23698701434).jpg |

`sample-photo-15-sea-sunset.jpg` のファイルのページには「Images from Unsplash (review needed)」の分類が付いている。この分類は、2017-06-05 より前に Unsplash に出た写真かを人が確かめる印 (分類のページ https://commons.wikimedia.org/wiki/Category:Images_from_Unsplash_(review_needed) の「have been uploaded to Unsplash prior to 5 June 2017」)。この写真は、Unsplash のページ (https://unsplash.com/photos/vot1mpfUwZA) が 2017-05-05 に Wayback Machine に保存されている (https://web.archive.org/web/20170505191239/https://unsplash.com/photos/vot1mpfUwZA 。2026-12-07 に Wayback Machine の API で保存の日時と状態 200 を確かめた) ため、ライセンスが変わる前に CC0 で出ていた写真として使う。
