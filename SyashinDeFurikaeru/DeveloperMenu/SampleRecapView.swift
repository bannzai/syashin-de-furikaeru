import SwiftUI

/// 開発者メニューの「見本で振り返りを開く」の画面。最初の画面と同じ RecapHomeView を、見本の写真・見本の評価・見本の保存先 (sampleRecapSources) で出す。
/// 見本の写真の枚数を変えられる (大きな数字が 1 行に収まるかを確かめるため)。評価の保存に失敗させられる (保存できなかった時のアラートを確かめるため)。見本の写真に付ける位置の組を選べる (行った場所のページの行の数を変えて確かめるため)。見本の写真に写っているものとする人の組を選べる (一緒に写った人のページの丸の数を変えて確かめるため)。顔をゆっくり調べさせられる (調べている途中の人のページを確かめるため)。PCC を使えない理由を選ぶと、PCC をその理由で使えないものとして流れを通す。「見本の評価を消す」で、評価の前の状態に戻せる
struct SampleRecapView: View {
    /// 振り返りに使う調整する値 (開発者メニューで編集中の値)
    let tuning: RecapTuning
    /// 見本で PCC を使えないものとして扱う理由。使えるものとして扱う時は nil
    @State private var unavailableReason: RecapUnavailableReason?
    /// 見本の評価の保存先の番号 (sampleRecapStore(generation:))。「見本の評価を消す」を押すたびに変え、
    /// RecapHomeView を作り直して (前の画面が進めていた評価は取り消される)「残りも選んでから見る」の表示を決め直させる。
    /// この画面を離れて戻っても同じ保存先を使うよう、画面の状態ではなく UserDefaults に置く (0: まだ一度も消していない時の番号)
    @AppStorage("debug_sample_recap_generation") private var generation = 0
    /// 見本の写真ライブラリの 1 年の写真の枚数。既定は sampleRecapDefaultPhotoCount。この画面を離れて戻っても同じ枚数で開くよう UserDefaults に置く
    @AppStorage("debug_sample_recap_photo_count") private var photoCount = sampleRecapDefaultPhotoCount
    /// 見本の写真に付ける位置の組。既定はモックの 6 か所。この画面を離れて戻っても同じ組で開くよう UserDefaults に置く
    @AppStorage("debug_sample_recap_place_set") private var placeSet = SampleRecapPlaceSet.mock
    /// 見本の写真に写っているものとする人の組。既定はモックの 6 人。この画面を離れて戻っても同じ組で開くよう UserDefaults に置く
    @AppStorage("debug_sample_recap_people_set") private var peopleSet = SampleRecapPeopleSet.mock
    /// 見本の評価を書き込めない保存先に保存させるか。画面を離れると元に戻す (戻し忘れて見本の評価が保存されないままにならないよう、画面の状態に置く)
    @State private var rejectsSaving = false
    /// 見本の顔を 1 枚ずつ待って返すか (sampleRecapSlowFaceCheckSeconds)。画面を離れると元に戻す
    @State private var checksFacesSlowly = false
    /// 振り返りを始める画面が、AI が写真を選ぶのを待つ間の画面を出しているか。出している間は見本の選択を隠し、最初の画面と同じく待つ間の画面に画面を空ける
    @State private var isShowingWaiting = false

    /// 見本の写真の枚数の選択 (変えると見本の評価を消す)・見本の行った場所の選択・見本の人の選択・PCC を使えない理由の選択・評価の保存に失敗させる切り替え・顔をゆっくり調べる切り替え・見本の評価を消すボタンと、振り返りを始める画面。待つ間は振り返りを始める画面だけを出す
    var body: some View {
        // RecapHomeView は Form の行に入れない。評価の後に行の高さが変わるのと振り返りの全画面の表示が重なると、表示されないことが simtunnel で 1 回あったため (原因は未確認)
        VStack {
            if !isShowingWaiting {
                Form {
                    Section {
                        // ja: 見本の写真の枚数
                        Picker("Sample photo count", selection: $photoCount) {
                            // 1: いちばん少ない数字 / 既定の枚数 / 3,482: モックの数字 / 123,456: 6 桁の数字が 1 行に収まるかを確かめる枚数 (issue #34 の完了条件の 3 つの枚数)
                            ForEach([1, sampleRecapDefaultPhotoCount, 3_482, 123_456], id: \.self) { count in
                                Text(verbatim: count.formatted()).tag(count)
                            }
                        }
                        // 選べる枚数を決めて入力の欄にしないのは、数字の入力の欄を simtunnel の操作で消して入れ直せず、桁の多すぎる枚数で写真ライブラリを作って画面が止まったため
                        .accessibilityIdentifier("debug_sample_recap_photo_count")
                        // 枚数を変えたら見本の評価を消す。見本の写真の割り当て (samplePhotoIndex) は月の枚数で決まり、前の枚数で評価した写真が残ると、同じ写真が何枚も並ぶため
                        .onChange(of: photoCount) {
                            generation = resetSampleRecapStores(generation: generation)
                        }
                        // ja: 見本の行った場所
                        Picker("Sample places", selection: $placeSet) {
                            // ja: モックの 6 か所
                            Text("6 places (mock)").tag(SampleRecapPlaceSet.mock)
                            // ja: 1 つの街だけ
                            Text("1 city only").tag(SampleRecapPlaceSet.singleCity)
                            // ja: 国内の 6 か所
                            Text("6 domestic places").tag(SampleRecapPlaceSet.domestic)
                            // ja: 24 か所 (いちばん多い時)
                            Text("24 places (maximum)").tag(SampleRecapPlaceSet.maximum)
                            // ja: 世界の 6 地域
                            Text("6 regions worldwide").tag(SampleRecapPlaceSet.worldwide)
                            // ja: 位置情報なし
                            Text("No location").tag(SampleRecapPlaceSet.noLocation)
                        }
                        .accessibilityIdentifier("debug_sample_recap_place_set")
                        // ja: 見本の一緒に写った人
                        Picker("Sample people", selection: $peopleSet) {
                            // ja: モックの 6 人
                            Text("6 people (mock)").tag(SampleRecapPeopleSet.mock)
                            // ja: 10 人 (出せる人数より多い)
                            Text("10 people (more than shown)").tag(SampleRecapPeopleSet.maximum)
                            // ja: 誰も写っていない
                            Text("No people").tag(SampleRecapPeopleSet.noPeople)
                        }
                        .accessibilityIdentifier("debug_sample_recap_people_set")
                        // ja: PCC を使えない理由
                        Picker("PCC unavailable reason", selection: $unavailableReason) {
                            // ja: なし (使える)
                            Text("None (available)").tag(RecapUnavailableReason?.none)
                            // ja: 対応していない端末
                            Text("Device not eligible").tag(RecapUnavailableReason?.some(.deviceNotEligible))
                            // ja: 準備ができていない
                            Text("System not ready").tag(RecapUnavailableReason?.some(.systemNotReady))
                            // ja: 上限に達した
                            Text("Quota limit reached").tag(RecapUnavailableReason?.some(.quotaLimitReached(resetDate: nil)))
                            // ja: 通信できない
                            Text("Network failure").tag(RecapUnavailableReason?.some(.networkFailure))
                        }
                        .accessibilityIdentifier("debug_sample_recap_unavailable_reason")
                        // ja: 評価の保存に失敗させる
                        Toggle("Fail to save evaluations", isOn: $rejectsSaving)
                            .accessibilityIdentifier("debug_sample_recap_rejects_saving")
                        // ja: 顔をゆっくり調べる
                        Toggle("Check faces slowly", isOn: $checksFacesSlowly)
                            .accessibilityIdentifier("debug_sample_recap_checks_faces_slowly")
                        // ja: 見本の評価を消す
                        Button("Delete sample evaluations", role: .destructive) {
                            generation = resetSampleRecapStores(generation: generation)
                        }
                        .accessibilityIdentifier("debug_delete_sample_evaluations")
                    }
                }
                // 540: 枚数・場所・人・理由の選択・保存に失敗させる切り替え・顔をゆっくり調べる切り替え・消すボタンの 7 行が収まる高さの見当 (6 行で 480 だった高さに 1 行分を足した)
                .frame(maxHeight: 540)
            }
            RecapHomeView(
                sources: sampleRecapSources(
                    photoCount: photoCount, placeSet: placeSet, peopleSet: peopleSet, unavailableReason: unavailableReason, generation: generation, rejectsSaving: rejectsSaving,
                    faceCheckSeconds: checksFacesSlowly ? sampleRecapSlowFaceCheckSeconds : 0),
                year: recapCalendar.component(.year, from: .now),
                tuning: tuning,
                isShowingWaiting: $isShowingWaiting
            )
            .padding()
            // 保存先と顔の調べ方と見本の人を切り替えたら作り直し、「残りも選んでから見る」の表示を切り替えた保存先で決め直させ、顔を選んだ速さと選んだ人で始めから調べさせる
            // (最初の画面は出た時から人を調べ始め、写真と年と調整する値が同じなら調べ直さないため)
            .id("\(generation)-\(rejectsSaving)-\(checksFacesSlowly)-\(peopleSet.rawValue)")
            // 待つ間は、待つ間の画面が残りの高さを全部使う
            if !isShowingWaiting {
                Spacer()
            }
        }
        // ja: 見本で振り返りを開く
        .navigationTitle("Open sample recap")
    }
}
