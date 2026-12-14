import CoreGraphics
import Foundation
import Observation
import UIKit

/// 今年の写真から一緒に写った人を求める処理 (loadRecapPeople) と、その途中と最後の結果。
/// 最初の画面は、振り返りを開く前 (アプリを起動して写真へのアクセスが許可されている時) から調べ始め、振り返りを開いている間と閉じた後も調べ続ける (人のページの番が来た時に人が並んでいるようにするため。issue #110)。
/// 写真ごとの顔は photoFacesStore が端末の中にだけ保存し (次に開いた時に調べ直さないため)、人の顔の切り抜きはこのオブジェクトがアプリの動いている間だけ持つ。どちらも端末の外へ送らない。
/// @Observable のクラスにするのは、調べている処理が書く途中の結果を、開いている振り返りの人のページが読んで描き直すため (SwiftUI の画面の状態として持つ)
@MainActor @Observable final class RecapPeopleScan {
    /// 人のページに並べる人 (写真の多い順)。調べている間に 1 人も決まっていない時 (調べ始める前を含む) は nil で、決まった人がいれば途中の結果を入れる。
    /// 調べ終えた時は、誰もいなくても空の配列。同じ写真と年と調整する値で調べ直している間は、前に調べ終えた結果に 1 人以上いれば前の結果のまま (誰もいなかった時は nil に戻して途中の結果を入れる)
    private(set) var people: [RecapPerson]?
    /// 今の写真と調整する値で、全部の写真を調べ終えたか
    private(set) var isFinished = false
    /// 調べている処理の進み具合。調べ始める前は nil
    private(set) var progress: RecapPeopleProgress?
    /// 進めている処理。同じ写真と調整する値で start された時は続け、違う時は取り消して調べ直す
    @ObservationIgnored private var task: Task<Void, Never>?
    /// 進めている (か調べ終えた) 処理の、写真と年と調整する値
    @ObservationIgnored private var scanningInput: (photos: [LibraryPhoto], year: Int, tuning: RecapTuning)?
    /// people に入っている、調べ終えた結果を求めた写真と年と調整する値。調べ終えた結果が無い時は nil
    @ObservationIgnored private var finishedInput: (photos: [LibraryPhoto], year: Int, tuning: RecapTuning)?
    /// 進めている処理が、finishedInput と同じ写真と年と調整する値の調べ直しで、前に調べ終えた結果に 1 人以上いるか。true の間は途中の結果を people に入れない (前に調べ終えた全部の結果を、途中の少ない人数で置き換えないため)
    @ObservationIgnored private var keepsPeopleUntilFinished = false
    /// start で調べ直した回数。取り消した前の処理が遅れて書く結果を見分けて捨てるために使う
    @ObservationIgnored private var generation = 0
    /// アプリが裏に回った後も調べ続けるために OS からもらっている時間の識別子。もらっていない時は .invalid
    @ObservationIgnored private var backgroundTaskIdentifier = UIBackgroundTaskIdentifier.invalid
    /// 低電力モードかを返す
    @ObservationIgnored private let isLowPowerModeEnabled: () -> Bool
    /// 裏で調べ続ける時間を OS に頼み、その識別子を返す。引数は、OS がくれた時間が尽きた時に呼ぶ処理
    @ObservationIgnored private let requestBackgroundTime: (@escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier
    /// requestBackgroundTime でもらった時間を OS に返す
    @ObservationIgnored private let returnBackgroundTime: (UIBackgroundTaskIdentifier) -> Void

    /// 低電力モードの判定と、裏で調べ続ける時間のもらい方・返し方を受け取る。
    /// 既定は端末の低電力モードの設定と UIApplication の beginBackgroundTask・endBackgroundTask (アプリが使う形)。テストは裏で続けるかの分岐を確かめるために差し替える
    init(
        isLowPowerModeEnabled: @escaping () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled },
        requestBackgroundTime: @escaping (@escaping @MainActor @Sendable () -> Void) -> UIBackgroundTaskIdentifier = { expiration in
            UIApplication.shared.beginBackgroundTask(withName: "RecapPeopleScan") { MainActor.assumeIsolated { expiration() } }
        },
        returnBackgroundTime: @escaping (UIBackgroundTaskIdentifier) -> Void = { UIApplication.shared.endBackgroundTask($0) }
    ) {
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.requestBackgroundTime = requestBackgroundTime
        self.returnBackgroundTime = returnBackgroundTime
    }

    /// photos (year 年の写真の一覧) の顔を loadRecapPeople で調べ始める。同じ写真と年と調整する値で調べている (か調べ損ねた写真も切り抜きの無い人も無しに調べ終えた) 時は何もしない (冪等)。
    /// 違う時は、進めている処理を取り消し、結果を消してから調べ直す。
    /// 調べ終えた回に調べ損ねた写真 (detectFaces が投げた写真) か切り抜きを読めなかった人 (loadFaceImage が nil を返した人) があった時は、調べ終えた結果を残したまま調べ直し、調べ終えた時に置き換える
    /// (写真の読み出しの一時的な失敗で、アプリを開き直すまでその写真の人が欠けたままや丸を色で塗ったままにしないため。調べ終えた写真は photoFacesStore が覚えていて読み直さず、切り抜きは読み直す。
    /// 切り抜きを読めない状態が続く間 (通信できない間の iCloud にだけある写真等) は、start を呼ぶたびに調べ直すが、人のページは前の結果のまま変わらない)。
    /// 調べ終えて誰もいなかった時は結果を残さず、初めて調べる時と同じく途中の結果を入れる (調べ直している間に「顔が見つからなかった」を出し続けないため)。
    /// 調べ始める前に photoFacesStore を photos と調整する値の版に合わせて整え、調べている間は photoFacesSaveIntervalPhotoCount 枚ごとと調べ終えた時に保存する
    /// (detectFaces が photoFacesStore に覚えた写真は読み直さない。アプリを開き直した時も保存した写真は読み直さない)。
    /// 調べている間は、アプリが裏に回っても OS が許す間 (UIApplication.beginBackgroundTask。数十秒の見込みで、長さは OS が決める) 調べ続ける。
    /// 低電力モードの時は裏で続けない (電池を使う処理を利用者が控えたいと選んでいるため。調べ始めた後に低電力モードにされた時は refreshBackgroundTime で返す)。OS がくれた時間が尽きた時は、取り消さずに OS に止められるままにし、アプリが前に出た時に続きから進む (時間は refreshBackgroundTime で頼み直す)
    /// timingRecorder がある時は、全部を調べ終えるまでを人の段 (RecapStage.people) として記録し、進み具合も記録する (開発者メニューの「開くまでの時間を測る」)
    func start(
        photos: [LibraryPhoto],
        year: Int,
        tuning: RecapTuning,
        detectFaces: @escaping @Sendable (String) async throws -> [DetectedFace],
        photoFacesStore: PhotoFacesStore,
        loadFaceImage: @escaping @Sendable (DetectedFace) async -> CGImage?,
        timingRecorder: RecapTimingRecorder?
    ) {
        if let scanningInput, scanningInput.photos == photos, scanningInput.year == year, scanningInput.tuning == tuning,
            !isFinished || ((progress?.failedPhotoCount ?? 0) == 0 && people?.allSatisfy({ $0.faceImage != nil }) != false)
        {
            return
        }
        task?.cancel()
        generation += 1
        scanningInput = (photos, year, tuning)
        // 調べ終えた結果が無い時と、調べ終えて誰もいなかった時は、残す人がいないため false (途中の結果を入れ、人のページは誰か見つかるまで「顔を探しています」を出す)
        keepsPeopleUntilFinished =
            people?.isEmpty == false && finishedInput.map { $0.photos == photos && $0.year == year && $0.tuning == tuning } ?? false
        if !keepsPeopleUntilFinished {
            people = nil
            finishedInput = nil
        }
        isFinished = false
        progress = nil
        endBackgroundTask()
        if !isLowPowerModeEnabled() {
            backgroundTaskIdentifier = requestBackgroundTime { [weak self] in self?.endBackgroundTask() }
        }
        task = Task { [weak self, generation = self.generation] in
            let found = await measured(recorder: timingRecorder, stage: .people) {
                await photoFacesStore.prepare(photos: photos, version: currentPhotoFacesVersion)
                return await loadRecapPeople(
                    photos: photos,
                    year: year,
                    calendar: recapCalendar,
                    tuning: tuning,
                    detectFaces: detectFaces,
                    loadFaceImage: loadFaceImage,
                    onProgress: { [weak self] progress in
                        if progress.scannedPhotoCount.isMultiple(of: photoFacesSaveIntervalPhotoCount) {
                            try? await photoFacesStore.save()
                        }
                        timingRecorder?.recordPeopleProgress(progress: progress)
                        await self?.receive(progress: progress, generation: generation)
                    },
                    onPeople: { [weak self] people in
                        timingRecorder?.recordPeople(photoCounts: people.map(\.photoCount))
                        await self?.receive(people: people, generation: generation)
                    }
                )
            }
            // 取り消した回の調べ終えた写真も、次に調べ直さないよう保存する。保存できない時 (端末の空きが無い等) は、次に開いた時に調べ直すだけで、人のページは変わらない
            try? await photoFacesStore.save()
            // 取り消した回 (調べ直した・この画面の状態を捨てた) の、途中で止めた結果は入れない
            guard !Task.isCancelled else { return }
            self?.finish(people: found, generation: generation)
        }
    }

    /// 調べ終えていなければ、進めている処理を取り消し、次の start で調べ直すようにする。調べ終えていれば何もしない (結果を残す)
    func stop() {
        guard !isFinished else { return }
        task?.cancel()
        task = nil
        scanningInput = nil
        endBackgroundTask()
    }

    /// 裏で調べ続けるために OS からもらう時間を、今の低電力モードに合わせる。調べている処理は取り消さない (何度呼んでもよい)。
    /// 低電力モードなら、もらっている時間を返す (調べ始めた後に低電力モードにされた時も裏で続けないため)。
    /// 低電力モードでなく、調べ終えていない処理を進めていて時間をもらっていなければ、頼み直す
    /// (OS がくれた時間が尽きた後に前に戻った時と、低電力モードを切った時に、次に裏に回った時も OS が許す間は調べ続けるため)。
    /// 調べ終えた後と、stop で止めた後は頼まない
    func refreshBackgroundTime() {
        guard !isLowPowerModeEnabled() else {
            endBackgroundTask()
            return
        }
        guard task != nil, !isFinished, backgroundTaskIdentifier == .invalid else { return }
        backgroundTaskIdentifier = requestBackgroundTime { [weak self] in self?.endBackgroundTask() }
    }

    /// 調べている処理を取り消す (この画面の状態を捨てた時に、調べ続けて端末の資源を使わないため)
    isolated deinit {
        task?.cancel()
        endBackgroundTask()
    }

    /// 裏で調べ続けるために OS からもらっている時間があれば返す。何度呼んでもよい
    private func endBackgroundTask() {
        guard backgroundTaskIdentifier != .invalid else { return }
        returnBackgroundTime(backgroundTaskIdentifier)
        backgroundTaskIdentifier = .invalid
    }

    /// generation の回の進み具合 progress を入れる。取り消した前の回の値は捨てる
    private func receive(progress: RecapPeopleProgress, generation: Int) {
        guard generation == self.generation else { return }
        self.progress = progress
    }

    /// generation の回の途中の結果 people を入れる。1 人も決まっていない途中の結果は入れない (人のページは、まだ 1 人も決まっていない間だけ探していることを書くため)。
    /// 取り消した前の回の値と、前に調べ終えた人を残して同じ写真で調べ直している回 (keepsPeopleUntilFinished) の値は捨てる
    private func receive(people: [RecapPerson], generation: Int) {
        guard generation == self.generation, !keepsPeopleUntilFinished, !people.isEmpty else { return }
        self.people = people
    }

    /// generation の回の最後の結果 people を入れ、調べ終えたことにする。取り消した前の回の値は捨てる
    private func finish(people: [RecapPerson], generation: Int) {
        guard generation == self.generation else { return }
        self.people = people
        finishedInput = scanningInput
        isFinished = true
        endBackgroundTask()
    }
}

/// 顔を調べている間に、調べた結果を端末に保存する間隔 (調べた写真の枚数)。
/// 1,000: アプリが途中で終わった時に調べ直す枚数の上限。simulator の Debug ビルドで 1 枚およそ 0.034 秒 (20,000 枚で 683 秒。issue #92) のため 30 秒ほどの分で、
/// 20,000 枚を調べる間に保存の書き直しは 20 回になる
nonisolated let photoFacesSaveIntervalPhotoCount = 1_000
