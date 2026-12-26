// テスト用の写真を写真ライブラリに足す画面は、App Store の審査に出すビルド (Release 構成) に入れない (TestPhotoLibrary.swift と同じ)
#if DEBUG
import Photos
import SwiftUI

/// テスト用の写真を足す・消す処理の進み具合。画面を離れても足す処理は続くため、画面ではなくアプリに 1 つだけ置き、画面を開き直しても同じ処理を見せ、二重に始めさせない。
/// SwiftUI の画面から変化を見るために、Observation の class にしている (struct では画面の外で 1 つに保てない)
@MainActor @Observable final class TestPhotosProgress {
    /// アプリに 1 つだけの進み具合
    static let shared = TestPhotosProgress()
    /// 年ごと・組ごとの、アルバムにあるその年の写真の枚数。足す処理の途中で振り返る年が変わっても別の年の枚数と混ざらないように、年ごとに分けて持つ
    private var countsByYear: [Int: [TestPhotoSet: Int]] = [:]
    /// 端末の空き (バイト)。読み直すたびに書く
    var availableBytes: Int64?
    /// 進めている足す処理・消す処理。進めている間はほかのボタンを押せなくし、「やめる」で取り消す
    var runningTask: Task<Void, Never>?
    /// 進めている処理を「やめる」で止められるか。足す処理は止められ、消す処理は 1 回の書き込みで途中で止まらないため止められない
    var isRunningTaskCancellable = false
    /// 最後に失敗した時のエラーの説明。成功した時は nil
    var errorDescription: String?

    /// operation を runningTask として進め、終わったら枚数と空きを読み直す。失敗した時はエラーの説明を出し、「やめる」で止めた時 (CancellationError) は出さない。
    /// isCancellable は「やめる」を出すか。進めている処理がある時は何もしない
    func run(isCancellable: Bool, operation: @escaping @Sendable () async throws -> Void) {
        guard runningTask == nil else { return }
        errorDescription = nil
        isRunningTaskCancellable = isCancellable
        runningTask = Task {
            do {
                try await operation()
            } catch is CancellationError {
                // 「やめる」で止めた時は失敗ではないため、エラーの説明を出さない
            } catch {
                errorDescription = String(describing: error)
            }
            runningTask = nil
            reload()
        }
    }

    /// set のアルバムにある year 年の写真の枚数。まだ数えていない時は nil
    func count(set: TestPhotoSet, year: Int) -> Int? {
        countsByYear[year]?[set]
    }

    /// 画面に出す、set のアルバムにある今の振り返る年の写真の枚数
    func currentRecapYearCount(set: TestPhotoSet) -> Int {
        // 0: まだ数えていない時 (画面を開いた時の読み直しの前) に出す枚数。すぐに数えた枚数に置き換わるため、数える前の表示を分けない
        count(set: set, year: currentRecapYear()) ?? 0
    }

    /// set のアルバムにある year 年の写真の枚数を count にする。ほかの年の枚数は変えない
    func updateCount(count: Int, set: TestPhotoSet, year: Int) {
        countsByYear[year, default: [:]][set] = count
    }

    /// 写真ライブラリへの書き込みの許可を求めてから、set のアルバムの year 年の写真が targetCount 枚になるまで addPhotos で足す処理を進める。
    /// addPhotos が知らせた枚数は、途中で振り返る年が変わっても year 年の枚数にする。進めている処理がある時は何もしない
    func add(
        set: TestPhotoSet,
        targetCount: Int,
        // 足し始めた時の振り返る年: 利用者がボタンを押した時に見ている年の写真を足すため
        year: Int = currentRecapYear(),
        // 写真ライブラリに足す本物の処理: アプリではいつもこれを使い、テストだけが、渡る値と、足している途中の枚数を確かめるために差し替える
        addPhotos:
            @escaping @Sendable (
                _ set: TestPhotoSet, _ targetCount: Int, _ year: Int, _ now: Date, _ calendar: Calendar, _ batchSize: Int, _ onProgress: @escaping @Sendable (Int) async -> Void
            ) async throws -> Void = addTestPhotos
    ) {
        run(isCancellable: true) {
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            try await addPhotos(
                set,
                targetCount,
                year,
                .now,
                recapCalendar,
                // 1 回の変更で書く写真のデータと、その間に作る次の回のデータが、メモリに 100 MB ほどで収まる枚数 (1 枚の大きさは TestPhotoSet.photoCount のコメントの実測)。
                // 小さい組は 400 枚で約 34 MB (変更の回数を減らす)、原寸の組は 25 枚で約 87 MB
                set == .many ? 400 : 25
            ) { count in await self.updateCount(count: count, set: set, year: year) }
        }
    }

    /// 組ごとの、アルバムにある year 年の写真の枚数と、端末の空きを読み直す。ほかの年の枚数は、消す処理の後に古い値が残らないように捨てる
    func reload(
        // 今の振り返る年: 画面に出すのはこの年の枚数のため。テストだけが、枚数の分かっている年を渡す
        year: Int = currentRecapYear()
    ) {
        countsByYear = [year: Dictionary(uniqueKeysWithValues: TestPhotoSet.allCases.map { ($0, testPhotoCount(set: $0, year: year, calendar: recapCalendar)) })]
        availableBytes = availableDiskBytes()
    }
}

/// 開発者メニューの「テスト用の写真」の画面。組 (TestPhotoSet) ごとに、200 枚まで・全部を足すボタンとアルバムにある振り返る年の写真の枚数を、全部の組に共通で、テスト用の写真を消すボタンと端末の空きを出す。
/// 足す処理と消す処理はどちらも何度押しても壊れない (足すのはアルバムにある振り返る年の写真の枚数の続きから目標の枚数まで、消すのはテスト用のアルバムの写真だけ。進めている処理がある間は、画面を開き直しても新しく始めない)
struct TestPhotosView: View {
    /// 足す・消す処理の進み具合
    @State private var progress = TestPhotosProgress.shared

    /// 組ごとの枚数と足すボタン、消すボタン、端末の空き、止めるボタン
    var body: some View {
        Form {
            ForEach(TestPhotoSet.allCases, id: \.self) { set in
                Section {
                    // ja: アルバムの写真: %1$lld / %2$lld 枚
                    Text("Photos in album: \(progress.currentRecapYearCount(set: set)) / \(set.photoCount)")
                        .monospacedDigit()
                        .accessibilityIdentifier("debug_test_photos_count_\(set.rawValue)")
                    // 200: issue #75 の手順で、全部を足す前に写真ライブラリの増え方を測る枚数 (測るのに足り、検証のマシンのディスクを大きく使わない枚数)
                    // ja: 200 枚まで足す
                    Button("Add up to 200") { progress.add(set: set, targetCount: 200) }
                        .disabled(progress.runningTask != nil)
                        .accessibilityIdentifier("debug_test_photos_add_200_\(set.rawValue)")
                    // ja: 全部足す
                    Button("Add all") { progress.add(set: set, targetCount: set.photoCount) }
                        .disabled(progress.runningTask != nil)
                        .accessibilityIdentifier("debug_test_photos_add_all_\(set.rawValue)")
                } header: {
                    Text(verbatim: "\(set.pixelWidth) × \(set.pixelHeight)")
                }
            }
            Section {
                // ja: 端末の空き: %@
                Text("Free disk: \(progress.availableBytes.map { $0.formatted(.byteCount(style: .file)) } ?? "-")")
                    .monospacedDigit()
                    .accessibilityIdentifier("debug_test_photos_free_disk")
                // ja: 読み直す
                Button("Reload") { progress.reload() }
                    .disabled(progress.runningTask != nil)
                    .accessibilityIdentifier("debug_test_photos_reload")
                // ja: テスト用の写真を消す
                Button("Delete test photos", role: .destructive) {
                    progress.run(isCancellable: false) { try await deleteTestPhotos() }
                }
                .disabled(progress.runningTask != nil)
                .accessibilityIdentifier("debug_test_photos_delete")
                if progress.runningTask != nil, progress.isRunningTaskCancellable {
                    // ja: やめる
                    Button("Stop") { progress.runningTask?.cancel() }
                        .accessibilityIdentifier("debug_test_photos_stop")
                }
            } footer: {
                if let errorDescription = progress.errorDescription {
                    Text(errorDescription)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("debug_test_photos_error")
                }
            }
        }
        // ja: テスト用の写真
        .navigationTitle("Test photos")
        .onAppear { progress.reload() }
    }
}
#endif
