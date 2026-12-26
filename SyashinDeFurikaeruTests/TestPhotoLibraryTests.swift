// テスト用の写真の作り方は DEBUG の条件が付いたビルドにだけある (TestPhotoLibrary.swift)
#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import Photos
import Testing

@testable import SyashinDeFurikaeru

/// テスト用の写真の作り方 (testPhotoPlan) と画像のデータ (testPhotoJPEGData)、足す処理の進み具合 (TestPhotosProgress) のテスト。
/// 複数のテストが同じアルバムに写真を足すため、同時に流して同じ名前のアルバムを 2 つ作らないように 1 件ずつ流す
@Suite(.serialized)
struct TestPhotoLibraryTests {
    /// テストで使う暦 (日本の時刻で数える)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    /// 年の途中 (12 月 11 日) を今にした時の、数の多さを見る組の全部の写真の作り方
    private func plans(now: Date) -> [TestPhotoPlan] {
        (0..<TestPhotoSet.many.photoCount).map {
            testPhotoPlan(index: $0, photoCount: TestPhotoSet.many.photoCount, year: 2026, now: now, calendar: calendar, samplePhotoCount: 17)
        }
    }

    /// 2026 年 12 月 11 日 12 時 (日本の時刻)
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 12))! }

    /// 全部の写真がその年の中で今より前に撮られ、月ごとの枚数が重みの順に偏る (8 月と 12 月が多く、1 月が少ない)
    @Test func spreadsPhotosOverTheYearWithMonthlyBias() {
        let plans = plans(now: now)
        #expect(plans.allSatisfy { $0.creationDate >= calendar.date(from: DateComponents(year: 2026))! && $0.creationDate <= now })
        let counts = Dictionary(grouping: plans) { calendar.component(.month, from: $0.creationDate) }.mapValues(\.count)
        #expect(counts.keys.sorted() == Array(1...12))
        #expect(counts[8]! > counts[7]! * 2)
        #expect(counts[12]! > counts[1]! * 3)
        #expect(counts.values.reduce(0, +) == 20_000)
    }

    /// 今が年の初め (2 月 10 日) の時は、写真を 1 月と 2 月だけに分け、来ていない 3 月より後に置かず、撮った日が今に揃わない (今と同じ時刻の写真は 1% より少ない。組の終わりの続きの写真だけが今に揃い得る)
    @Test func placesPhotosOnlyInMonthsThatHaveCome() {
        let february = calendar.date(from: DateComponents(year: 2026, month: 2, day: 10, hour: 12))!
        let earlyPlans = plans(now: february)
        #expect(Set(earlyPlans.map { calendar.component(.month, from: $0.creationDate) }) == [1, 2])
        #expect(earlyPlans.filter { $0.creationDate == february }.count < earlyPlans.count / 100)
    }

    /// 5 枚ごとの後ろの 3 枚は 1 秒おきに撮った続きの写真になる (近い写真をまとめる処理が働く)
    @Test func includesBursts() {
        let plans = plans(now: now)
        #expect(plans[3].creationDate.timeIntervalSince(plans[2].creationDate) == 1)
        #expect(plans[4].creationDate.timeIntervalSince(plans[3].creationDate) == 1)
        #expect(plans[2].creationDate.timeIntervalSince(plans[0].creationDate) == 3600)
    }

    /// 10 枚のうち 6 枚に位置があり、位置は家と旅行先のいくつかの場所の近く (約 400 m の内側) にまとまる
    @Test func clustersLocationsAroundFewPlaces() {
        let locations = plans(now: now).compactMap(\.location)
        #expect(locations.count == 12_000)
        // 0.004 度: 緯度で約 440 m。どの位置も、家か旅行先のどれかの緯度と経度からそれぞれ 0.004 度の内側にある
        #expect(
            locations.allSatisfy { location in
                ([testPhotoHome] + Array(testPhotoTrips.values)).contains { center in
                    abs(location.latitude - center.latitude) <= 0.004 && abs(location.longitude - center.longitude) <= 0.004
                }
            }
        )
    }

    /// 色相 hue (0〜1。1 以上は小数の部分) の 6 つの区間それぞれの真ん中と、区間の始まりの 0、1 を超えた値で、鮮やかな色の赤・緑・青を返す
    @Test func convertsHueToSaturatedColor() {
        for (hue, expected) in [
            (0.0, (1.0, 0.0, 0.0)),
            (1 / 12, (1, 0.5, 0)),
            (3.0 / 12, (0.5, 1.0, 0.0)),
            (5.0 / 12, (0.0, 1.0, 0.5)),
            (7.0 / 12, (0.0, 0.5, 1.0)),
            (9.0 / 12, (0.5, 0.0, 1.0)),
            (11.0 / 12, (1.0, 0.0, 0.5)),
            (1.25, (0.5, 1.0, 0.0)),
        ] as [(Double, (Double, Double, Double))] {
            let color = hsbToRGB(hue: hue)
            // 1e-9: 色相を 6 倍して区間に分ける時の浮動小数の誤差の分
            #expect(abs(color.red - expected.0) < 1e-9 && abs(color.green - expected.1) < 1e-9 && abs(color.blue - expected.2) < 1e-9, "hue: \(hue)")
        }
    }

    /// 同じ番号には同じ作り方を返す (途中で止めて足し直しても続きが同じになる)
    @Test func returnsSamePlanForSameIndex() {
        #expect(
            testPhotoPlan(index: 1234, photoCount: 20_000, year: 2026, now: now, calendar: calendar, samplePhotoCount: 17)
                == testPhotoPlan(index: 1234, photoCount: 20_000, year: 2026, now: now, calendar: calendar, samplePhotoCount: 17)
        )
    }

    /// 見本の写真・切り抜く位置・色を番号で変え、続く番号の写真が同じ絵にならない
    @Test func variesSourceCropAndTint() {
        let plans = (0..<200).map { testPhotoPlan(index: $0, photoCount: 20_000, year: 2026, now: now, calendar: calendar, samplePhotoCount: 17) }
        #expect(Set(plans.map(\.samplePhotoIndex)).count == 17)
        #expect(Set(plans.map { "\($0.samplePhotoIndex)-\($0.cropX)-\($0.cropY)-\($0.tintHue)" }).count == 200)
    }

    /// 作ったデータは、組の幅と高さの JPEG になる
    @Test func encodesJPEGWithSetSize() throws {
        let context = try #require(
            CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 480, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        )
        context.setFillColor(CGColor(srgbRed: 0.2, green: 0.6, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        // #require の中に #require を入れ子にできない (マクロの再帰の展開になる) ため、Optional を flatMap でつなぐ
        let imageSource = try #require(
            context.makeImage()
                .flatMap {
                    testPhotoJPEGData(
                        source: $0,
                        plan: testPhotoPlan(index: 7, photoCount: 20_000, year: 2026, now: now, calendar: calendar, samplePhotoCount: 1),
                        pixelWidth: TestPhotoSet.many.pixelWidth,
                        pixelHeight: TestPhotoSet.many.pixelHeight
                    )
                }
                .flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        )
        #expect(CGImageSourceGetType(imageSource) as String? == "public.jpeg")
        let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        #expect(image.width == 512)
        #expect(image.height == 384)
    }

    /// set のアルバムにある全部の写真の、撮った年を calendar で数えたもの。calendar には写真を足した時の暦を渡す (年の初めと終わりの写真は、時間帯が違うと別の年になる)。
    /// 年で絞る処理 (testPhotoCount) を使わずに数え、その処理が壊れた時に見分ける。
    /// 写真ライブラリ全体を数えると、simulator に初めから入っている見本の写真が混ざりうるため、アルバムの写真だけを見る
    private func albumPhotoYears(set: TestPhotoSet, calendar: Calendar) throws -> [Int] {
        let assets = PHAsset.fetchAssets(in: try #require(testPhotoAlbum(title: set.albumTitle)), options: nil)
        return assets.objects(at: IndexSet(integersIn: 0..<assets.count)).compactMap(\.creationDate).map { calendar.component(.year, from: $0) }
    }

    /// 年ごとに枚数を数えて足す。別の年の写真が先にアルバムにあっても、求めた年の写真を目標の枚数まで足し、もう一度足しても増えない
    /// (2011 年・2012 年: ほかのテストが読む年と重ならない年。写真は simulator の写真ライブラリに残るが、足し直しても増えない)
    @Test func addsPhotosForEachYear() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        for year in [2011, 2012, 2012] {
            try await addTestPhotos(set: .many, targetCount: 2, year: year, now: .now, calendar: calendar, batchSize: 2, onProgress: { _ in })
        }
        let years = try albumPhotoYears(set: .many, calendar: calendar)
        #expect(years.filter { $0 == 2011 }.count == 2)
        #expect(years.filter { $0 == 2012 }.count == 2)
    }

    /// 足す番号の範囲は、アルバムの枚数の続きから目標の枚数までで、組の枚数を超えず、目標に届いていれば空になる
    @Test func indexRangeContinuesFromAlbumCountUpToTarget() {
        #expect(testPhotoIndexRange(albumCount: 0, targetCount: 200, photoCount: 1_000) == 0..<200)
        #expect(testPhotoIndexRange(albumCount: 150, targetCount: 200, photoCount: 1_000) == 150..<200)
        #expect(testPhotoIndexRange(albumCount: 200, targetCount: 200, photoCount: 1_000).isEmpty)
        #expect(testPhotoIndexRange(albumCount: 250, targetCount: 200, photoCount: 1_000).isEmpty)
        #expect(testPhotoIndexRange(albumCount: 0, targetCount: 1_001, photoCount: 1_000) == 0..<1_000)
        #expect(testPhotoIndexRange(albumCount: 1_000, targetCount: 1_000, photoCount: 1_000).isEmpty)
    }

    /// 足す処理を進めている間に run をもう一度呼んでも、2 つ目の処理は始まらない (画面を開き直して押しても二重に足さない)。進めていた処理が終わった後は、次の処理を始められる
    @MainActor @Test func runDoesNotStartSecondOperationWhileRunning() async {
        let progress = TestPhotosProgress()
        let started = OperationCounter()
        let (gate, release) = AsyncStream.makeStream(of: Void.self)
        progress.run(isCancellable: true) {
            await started.increment()
            for await _ in gate { break }
        }
        progress.run(isCancellable: true) { await started.increment() }
        release.yield()
        await progress.runningTask?.value
        #expect(await started.count == 1)
        progress.run(isCancellable: true) { await started.increment() }
        await progress.runningTask?.value
        #expect(await started.count == 2)
    }

    /// 足すボタンの処理は、渡した年の写真だけを目標の枚数まで写真ライブラリに足す
    /// (2018 年: ほかのテストが写真を足す年とも、その前後の年とも重ならない年。同じアルバムを日本の時刻で数えるテストがあり、端末の時間帯で足した年の初めの写真は、日本の時刻では前の年になることがあるため。写真は simulator の写真ライブラリに残るが、足し直しても増えない)
    @MainActor @Test func addAddsPhotosOfGivenYearToLibrary() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        let progress = TestPhotosProgress()
        progress.add(set: .many, targetCount: 2, year: 2018)
        await progress.runningTask?.value
        #expect(progress.errorDescription == nil)
        #expect(try albumPhotoYears(set: .many, calendar: recapCalendar).filter { $0 == 2018 }.count == 2)
    }

    /// 年を渡さずに足した時 (画面のボタン) は、今の振り返る年の写真を、押したボタンの組と目標の枚数で足す
    @MainActor @Test func addUsesCurrentRecapYearByDefault() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        let progress = TestPhotosProgress()
        let year = currentRecapYear()
        let (requested, report) = AsyncStream.makeStream(of: (set: TestPhotoSet, targetCount: Int, year: Int).self)
        progress.add(set: .fullResolution, targetCount: 200) { set, targetCount, addedYear, _, _, _, _ in
            report.yield((set, targetCount, addedYear))
        }
        await progress.runningTask?.value
        report.finish()
        var requests: [(set: TestPhotoSet, targetCount: Int, year: Int)] = []
        for await request in requested { requests.append(request) }
        #expect(requests.map(\.set) == [.fullResolution])
        #expect(requests.map(\.targetCount) == [200])
        #expect(requests.map(\.year) == [year])
    }

    /// 足す処理が、今の振り返る年と違う年の枚数を知らせても (足し始めた後に振り返る年が変わった時)、画面に出す今の振り返る年の枚数は変わらず、知らせた枚数は足している年の枚数になる。写真を足す年も、足し始めた年のまま変わらない
    @MainActor @Test func addReportsCountForYearBeingAdded() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        let progress = TestPhotosProgress()
        let year = currentRecapYear()
        progress.updateCount(count: 30, set: .many, year: year)
        let (reported, report) = AsyncStream.makeStream(of: Int.self)
        let (gate, release) = AsyncStream.makeStream(of: Void.self)
        progress.add(set: .many, targetCount: 400, year: year - 1) { _, _, addedYear, _, _, _, onProgress in
            await onProgress(400)
            report.yield(addedYear)
            for await _ in gate { break }
        }
        // 終わると読み直して別の年の枚数を捨てるため、足している間に確かめる
        for await addedYear in reported {
            #expect(addedYear == year - 1)
            break
        }
        #expect(progress.currentRecapYearCount(set: .many) == 30)
        #expect(progress.count(set: .many, year: year - 1) == 400)
        release.yield()
        await progress.runningTask?.value
    }

    /// 画面に出す枚数は、別の年の枚数だけがある時 (今の振り返る年をまだ数えていない時) は 0 で、今の振り返る年の枚数が届くとその枚数になる
    @MainActor @Test func currentRecapYearCountIgnoresOtherYears() {
        let progress = TestPhotosProgress()
        let year = currentRecapYear()
        progress.updateCount(count: 400, set: .many, year: year - 1)
        #expect(progress.currentRecapYearCount(set: .many) == 0)
        progress.updateCount(count: 30, set: .many, year: year)
        #expect(progress.currentRecapYearCount(set: .many) == 30)
    }

    /// 別の年の枚数を書いても、ほかの年の枚数は変わらない
    @MainActor @Test func updateCountDoesNotChangeOtherYears() {
        let progress = TestPhotosProgress()
        progress.updateCount(count: 30, set: .many, year: 2026)
        progress.updateCount(count: 400, set: .many, year: 2025)
        #expect(progress.count(set: .many, year: 2026) == 30)
        #expect(progress.count(set: .many, year: 2025) == 400)
    }

    /// 同じ年の枚数が続けて届いた時は最後の枚数になり、ほかの組の枚数は変わらない。まだ数えていない年と組は nil
    @MainActor @Test func updateCountKeepsLatestCountForEachSet() {
        let progress = TestPhotosProgress()
        #expect(progress.count(set: .many, year: 2025) == nil)
        progress.updateCount(count: 0, set: .many, year: 2025)
        #expect(progress.count(set: .many, year: 2025) == 0)
        progress.updateCount(count: 25, set: .fullResolution, year: 2025)
        progress.updateCount(count: 800, set: .many, year: 2025)
        #expect(progress.count(set: .many, year: 2025) == 800)
        #expect(progress.count(set: .fullResolution, year: 2025) == 25)
    }

    /// 読み直すと、振り返る年の枚数が全部の組に入り、ほかの年の枚数は残らない (消す処理の後に、消した写真の枚数を出さない)
    @MainActor @Test func reloadKeepsOnlyCurrentRecapYear() {
        let progress = TestPhotosProgress()
        let year = currentRecapYear()
        // -1: 数えた枚数ではあり得ない値。読み直した値に置き換わったことを見分ける
        for set in TestPhotoSet.allCases { progress.updateCount(count: -1, set: set, year: year) }
        progress.updateCount(count: 400, set: .many, year: year - 1)
        progress.reload()
        #expect(TestPhotoSet.allCases.allSatisfy { (progress.count(set: $0, year: year) ?? -1) >= 0 })
        #expect(progress.count(set: .many, year: year - 1) == nil)
    }

    /// 読み直すと、組ごとの枚数が、アルバムに足したその年の写真の枚数と一致する。前の年と次の年の枚数は混ざらない
    /// (2014 年〜2016 年: ほかのテストが写真を足さない年。年と組で枚数を変え、別の年か別の組を数えた時に見分ける)
    @MainActor @Test func reloadCountsPhotosOfGivenYearForEachSet() async throws {
        try #require(PhotoKitLibrary().access() == .authorized)
        for (set, year, count) in [(TestPhotoSet.many, 2014, 1), (.many, 2015, 3), (.many, 2016, 2), (.fullResolution, 2015, 1)] {
            try await addTestPhotos(set: set, targetCount: count, year: year, now: .now, calendar: recapCalendar, batchSize: count, onProgress: { _ in })
        }
        // 足した枚数が決めたとおりであることを、読み直す処理とは別の数え方で先に確かめる
        #expect(try albumPhotoYears(set: .many, calendar: recapCalendar).filter { $0 == 2015 }.count == 3)
        #expect(try albumPhotoYears(set: .fullResolution, calendar: recapCalendar).filter { $0 == 2015 }.count == 1)
        let progress = TestPhotosProgress()
        progress.reload(year: 2015)
        #expect(progress.count(set: .many, year: 2015) == 3)
        #expect(progress.count(set: .fullResolution, year: 2015) == 1)
    }

    /// 処理がエラーを投げた時は、エラーの説明を出して次の処理を始められる状態に戻り、次の処理を始めた時にエラーの説明を消す
    @MainActor @Test func runShowsErrorAndAllowsNextOperation() async {
        /// 処理が投げるエラー
        struct AddingFailed: Error {}
        let progress = TestPhotosProgress()
        progress.run(isCancellable: true) { throw AddingFailed() }
        await progress.runningTask?.value
        #expect(progress.errorDescription != nil)
        #expect(progress.runningTask == nil)
        let (gate, release) = AsyncStream.makeStream(of: Void.self)
        progress.run(isCancellable: true) { for await _ in gate { break } }
        #expect(progress.errorDescription == nil)
        release.yield()
        await progress.runningTask?.value
    }

    /// 足す処理は「やめる」で止められ、消す処理 (1 回の書き込みで途中で止まらない) は止められない
    @MainActor @Test func runRecordsWhetherOperationIsCancellable() async {
        let progress = TestPhotosProgress()
        progress.run(isCancellable: false) {}
        #expect(progress.isRunningTaskCancellable == false)
        await progress.runningTask?.value
        progress.run(isCancellable: true) {}
        #expect(progress.isRunningTaskCancellable == true)
        await progress.runningTask?.value
    }

    /// 「やめる」で止めた時 (処理が CancellationError を投げた時) は、エラーの説明を出さずに次の処理を始められる状態に戻る
    @MainActor @Test func runDoesNotShowErrorWhenStopped() async {
        let progress = TestPhotosProgress()
        progress.run(isCancellable: true) { throw CancellationError() }
        await progress.runningTask?.value
        #expect(progress.errorDescription == nil)
        #expect(progress.runningTask == nil)
    }
}

/// 始まった処理の数を数える
actor OperationCounter {
    /// 始まった処理の数
    private(set) var count = 0

    /// 数を 1 つ増やす
    func increment() {
        count += 1
    }
}
#endif
