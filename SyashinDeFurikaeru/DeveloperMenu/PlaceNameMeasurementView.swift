import SwiftUI

/// 開発者メニューの、行った場所を Apple の地図のサービスで求めて確かめる画面。
/// 見本の写真ライブラリ (24 か所の位置の組の位置を付けた写真。日本・台湾・米国・英国の地名と長い地名を含むため) から、振り返りを開く時と同じ loadRecapPlaces で場所を選び、
/// 地名は見本ではなく本番と同じ cityNameWithAppleMaps (MKReverseGeocodingRequest) で求める。
/// 差し替えているのは写真ライブラリと、本番が地名を覚える PlaceNameMemory を通さないことだけで、場所の選び方・座標の丸め・地図のサービスへの問い合わせは本番と同じ処理を通る。
/// PlaceNameMemory を通さないのは、2 回目からの実測が覚えた地名を返して地図のサービスに問い合わせず、問い合わせた数と通信できるかを確かめられなくなるため
struct PlaceNameMeasurementView: View {
    /// 場所の選び方と丸める桁に使う調整する値
    let tuning: RecapTuning
    /// 最後に求めた行った場所。まだ求めていない時は nil
    @State private var places: [RecapPlace]?
    /// 地図のサービスに問い合わせた、丸めた座標の数
    @State private var requestCount = 0
    /// 求めている間は true
    @State private var isLoading = false

    /// 求めるボタン・求めた結果 (行った場所の一覧と問い合わせた数) を並べる
    var body: some View {
        Form {
            Section {
                Button {
                    Task { await measure() }
                } label: {
                    // ja: Apple の地図のサービスで地名を求める
                    Text("Look up place names with Apple Maps")
                }
                .disabled(isLoading)
                .accessibilityIdentifier("debug_place_name_measurement_run")
            }
            if isLoading {
                ProgressView()
            }
            if let places {
                Section {
                    // ja: 問い合わせた座標の数: %lld
                    Text("Requested coordinates: \(requestCount)")
                        .accessibilityIdentifier("debug_place_name_measurement_request_count")
                    ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                        // ja: %lld 月 %@
                        Text("Month \(place.month): \(place.name)")
                            .accessibilityIdentifier("debug_place_name_measurement_place")
                    }
                    if places.isEmpty {
                        // ja: 地名が 1 つも返らなかった
                        Text("No place names were returned")
                    }
                }
            }
        }
        // ja: 地名の取得の実測
        .navigationTitle("Place name measurement")
    }

    /// 見本の写真から振り返りを開く時と同じ処理で行った場所を求め、結果と問い合わせた座標の数を画面に置く。何度押しても同じ見本から求め直すだけで、保存はしない
    private func measure() async {
        isLoading = true
        let counter = PlaceNameRequestCounter()
        let year = recapCalendar.component(.year, from: .now)
        places = await loadRecapPlaces(
            photos: await SampleRecapPhotoLibrary(photoCount: sampleRecapDefaultPhotoCount, placeSet: .maximum)
                .photos(year: year, calendar: recapCalendar),
            year: year,
            calendar: recapCalendar,
            tuning: tuning,
            placeName: { coordinate in
                await counter.increment()
                return await cityNameWithAppleMaps(coordinate: coordinate)
            }
        )
        requestCount = await counter.count
        isLoading = false
    }
}

/// 地図のサービスに問い合わせた回数を数える
private actor PlaceNameRequestCounter {
    /// 問い合わせた回数
    private(set) var count = 0

    /// 問い合わせた回数を 1 増やす
    func increment() {
        count += 1
    }
}
