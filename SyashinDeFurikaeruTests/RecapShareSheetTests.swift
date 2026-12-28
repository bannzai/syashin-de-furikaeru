import SwiftUI
import Testing
import UIKit

@testable import SyashinDeFurikaeru

/// 共有シートのテストで、画面の状態を外から読み書きするためのもの
@Observable
private final class ShareSheetTestState {
    /// 振り返りの画面にあたる、全画面の画面を開いているか
    var isRecapPresented = true
    /// 共有シートに渡しているファイル
    var sharedFileURL: URL? {
        didSet {
            if sharedFileURL == nil {
                finishCount += 1
            }
        }
    }
    /// 振り返りの時計
    var clock = RecapPlaybackClock(pageCount: 1, startDate: .now)
    /// 共有を終えた (sharedFileURL を nil に戻された) 回数
    var finishCount = 0

    /// 本物の振り返りと同じく、共有の理由で時計を止めてから、共有シートにファイルを渡す
    func share(fileURL: URL) {
        clock.pause(reason: .sharing, now: .now)
        sharedFileURL = fileURL
    }
}

/// 本物の振り返りと同じ重なり (最初の画面 → 全画面の振り返り → 共有シート) を作る画面
private struct ShareSheetTestView: View {
    /// 画面の状態
    @Bindable var state: ShareSheetTestState

    /// 最初の画面の上に、共有シートを開ける全画面の画面を出す
    var body: some View {
        Color.white.fullScreenCover(isPresented: $state.isRecapPresented) {
            Color.black.recapShareSheet(sharedFileURL: $state.sharedFileURL, clock: $state.clock)
        }
    }
}

/// 終わりを知らせる時の、共有シートの閉じ具合
enum ShareSheetClosingState {
    /// 開いたまま、閉じ始めていない
    case open
    /// 閉じている途中
    case dismissing
    /// 閉じ終わった
    case dismissed
}

/// 振り返りの上に開く共有シートを閉じた時に、振り返りが残ることのテスト。
/// 共有シートの中の項目はアプリの外のプロセスが描いていてテストから押せないため、項目を選んだ時に共有シートが行うこと (自分を閉じる・completionWithItemsHandler を呼ぶ) をテストから行う。
/// 行う順番は iOS 27.0 の simulator で記録したものに合わせる。保存は閉じている途中に、コピーと×は閉じ終わってから終わりを知らせる
@MainActor
@Suite(.serialized)
struct RecapShareSheetTests {
    /// 「画像を保存」「ビデオを保存」のように、共有シートが自分で閉じている途中に終わりを知らせた時、振り返りが残り、ファイルが消える。続けて同じ場所のファイルで 2 回目も開ける
    @Test func recapStaysWhenSheetFinishesWhileDismissingItself() async throws {
        let state = ShareSheetTestState()
        let window = try await showRecap(state: state)
        defer { window.isHidden = true }
        for finishCount in 1...2 {
            let fileURL = try makeSharedFile()
            state.share(fileURL: fileURL)
            let activityViewController = try await openedActivityViewController(window: window)
            activityViewController.dismiss(animated: true)
            try #require(activityViewController.presentingViewController != nil)
            activityViewController.completionWithItemsHandler?(.saveToCameraRoll, true, nil, nil)
            try await expectOnlyShareSheetClosed(window: window, state: state, fileURL: fileURL, finishCount: finishCount)
        }
    }

    /// コピーした時・×で閉じた時 (completed が false) のように、共有シートが閉じ終わってから終わりを知らせた時も、振り返りが残り、ファイルが消える
    @Test(arguments: [(UIActivity.ActivityType?.some(.copyToPasteboard), true), (nil, false)])
    func recapStaysWhenSheetFinishesAfterDismissingItself(activityType: UIActivity.ActivityType?, completed: Bool) async throws {
        let state = ShareSheetTestState()
        let window = try await showRecap(state: state)
        defer { window.isHidden = true }
        let fileURL = try makeSharedFile()
        state.share(fileURL: fileURL)
        let activityViewController = try await openedActivityViewController(window: window)
        await dismissCompletely(activityViewController: activityViewController)
        activityViewController.completionWithItemsHandler?(activityType, completed, nil, nil)
        try await expectOnlyShareSheetClosed(window: window, state: state, fileURL: fileURL, finishCount: 1)
    }

    /// 選んだ共有先の画面だけを取り消して共有シートが残っている間は、ファイルを消さず、続けて共有できる
    @Test func fileRemainsWhileSheetStaysOpenAfterActivityCancelled() async throws {
        let state = ShareSheetTestState()
        let window = try await showRecap(state: state)
        defer { window.isHidden = true }
        let fileURL = try makeSharedFile()
        state.share(fileURL: fileURL)
        let activityViewController = try await openedActivityViewController(window: window)
        activityViewController.completionWithItemsHandler?(.airDrop, false, nil, nil)
        #expect(state.finishCount == 0)
        #expect(state.sharedFileURL == fileURL)
        #expect(state.clock.isPaused)
        #expect(FileManager.default.fileExists(atPath: fileURL.path()))
        activityViewController.dismiss(animated: true)
        activityViewController.completionWithItemsHandler?(nil, false, nil, nil)
        try await expectOnlyShareSheetClosed(window: window, state: state, fileURL: fileURL, finishCount: 1)
    }

    /// 共有シートが残ったまま共有先だけを取り消した時 (fileRemainsWhileSheetStaysOpenAfterActivityCancelled) と条件が 1 つだけ違う時は、知らせを受けたその場で共有を終える。続けてもう一度知らせても、終えるのは 1 回だけ
    @Test(arguments: [
        (UIActivity.ActivityType?.none, false, ShareSheetClosingState.open),
        (.airDrop, true, .open),
        (.airDrop, false, .dismissing),
        (.airDrop, false, .dismissed),
    ])
    func finishesOnceUnlessOnlyActivityCancelled(activityType: UIActivity.ActivityType?, completed: Bool, closingState: ShareSheetClosingState) async throws {
        let state = ShareSheetTestState()
        let window = try await showRecap(state: state)
        defer { window.isHidden = true }
        let fileURL = try makeSharedFile()
        state.share(fileURL: fileURL)
        let activityViewController = try await openedActivityViewController(window: window)
        // 閉じる時に UIKit が自分で知らせると、テストからの知らせで終えたのかを見分けられないため、閉じる間は外しておく
        let completionHandler = try #require(activityViewController.completionWithItemsHandler)
        activityViewController.completionWithItemsHandler = nil
        switch closingState {
        case .open:
            break
        case .dismissing:
            activityViewController.dismiss(animated: true)
            try #require(activityViewController.isBeingDismissed)
        case .dismissed:
            await dismissCompletely(activityViewController: activityViewController)
            try #require(activityViewController.presentingViewController == nil)
        }
        activityViewController.completionWithItemsHandler = completionHandler
        activityViewController.completionWithItemsHandler?(activityType, completed, nil, nil)
        #expect(state.finishCount == 1)
        activityViewController.completionWithItemsHandler?(activityType, completed, nil, nil)
        #expect(state.finishCount == 1)
        if closingState == .open {
            activityViewController.dismiss(animated: true)
        }
        try await expectOnlyShareSheetClosed(window: window, state: state, fileURL: fileURL, finishCount: 1)
    }

    /// コピーのように閉じ終わってから終わりを知らせる共有先では、閉じてから知らせが届くまでの間に画面が更新されても、同じファイルの共有シートを開き直さない
    @Test func sheetDoesNotReopenBeforeFinishIsNotified() async throws {
        let window = try makeWindow()
        defer { window.isHidden = true }
        let presenter = RecapShareSheetPresenter()
        window.rootViewController = presenter
        window.makeKeyAndVisible()
        presenter.fileURL = try makeSharedFile()
        presenter.openShareSheetIfNeeded()
        try await waitUntil { presenter.presentedViewController?.isBeingPresented == false }
        let activityViewController = try #require(presenter.presentedViewController as? UIActivityViewController)
        activityViewController.completionWithItemsHandler = nil
        await dismissCompletely(activityViewController: activityViewController)
        presenter.openShareSheetIfNeeded()
        // 共有シートは、開く操作の直後にはまだ出ていないことがあるため、1 回だけでなく続けて見る
        try await checkRepeatedly {
            try #require(presenter.presentedViewController == nil)
        }
    }

    /// アプリの画面の上に重ねる、まだ表示していない window を作って返す
    private func makeWindow() throws -> UIWindow {
        UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
    }

    /// 共有シートを閉じ、閉じ終わってから戻る
    private func dismissCompletely(activityViewController: UIActivityViewController) async {
        await withCheckedContinuation { continuation in
            activityViewController.dismiss(animated: true) { continuation.resume() }
        }
    }

    /// state の画面を window に出し、全画面の振り返りが開き終わるまで待って window を返す
    private func showRecap(state: ShareSheetTestState) async throws -> UIWindow {
        let window = try makeWindow()
        window.rootViewController = UIHostingController(rootView: ShareSheetTestView(state: state))
        window.makeKeyAndVisible()
        try await waitUntil {
            guard let recapViewController = window.rootViewController?.presentedViewController else { return false }
            return !recapViewController.isBeingPresented && recapViewController.viewIfLoaded?.window != nil
        }
        return window
    }

    /// 振り返りの上に共有シートが開き終わるまで待ち、開いた UIActivityViewController を返す
    private func openedActivityViewController(window: UIWindow) async throws -> UIActivityViewController {
        try await waitUntil {
            guard let sheetViewController = window.rootViewController?.presentedViewController?.presentedViewController else { return false }
            return !sheetViewController.isBeingPresented && activityViewController(viewController: sheetViewController) != nil
        }
        return try #require(window.rootViewController?.presentedViewController?.presentedViewController.flatMap { activityViewController(viewController: $0) })
    }

    /// viewController 自身か、その子の中にある UIActivityViewController を返す。無い時は nil
    private func activityViewController(viewController: UIViewController) -> UIActivityViewController? {
        viewController as? UIActivityViewController ?? viewController.children.lazy.compactMap { activityViewController(viewController: $0) }.first
    }

    /// 共有シートだけが閉じて振り返りが残り、fileURL が消え、時計が動き、共有を終えた回数が finishCount であることを確かめる
    private func expectOnlyShareSheetClosed(window: UIWindow, state: ShareSheetTestState, fileURL: URL, finishCount: Int) async throws {
        try await waitUntil {
            state.sharedFileURL == nil && window.rootViewController?.presentedViewController?.presentedViewController == nil
        }
        // 振り返りまで閉じる時は、共有シートが閉じた後に閉じ始めるため、1 回だけでなく続けて見る
        try await checkRepeatedly {
            try #require(state.isRecapPresented)
            try #require(window.rootViewController?.presentedViewController?.isBeingDismissed == false)
        }
        #expect(state.finishCount == finishCount)
        #expect(!state.clock.isPaused)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path()))
    }

    /// 共有に渡す見本の画像のファイルを一時フォルダに作り、その場所を返す。本物の共有と同じく、毎回同じ場所に作る
    private func makeSharedFile() throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory.appending(path: "share-sheet-test.png")
        try #require(UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { $0.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }.pngData()).write(to: fileURL)
        return fileURL
    }

    /// 画面の状態を見る間隔。共有シートや振り返りが開く・閉じる動き (1 秒かからない見当) の途中を何度も見られる短さにする
    private static let checkInterval = Duration.milliseconds(50)

    /// condition が true になるまで待つ。上限の時間を過ぎても true にならなければ失敗にして投げる
    private func waitUntil(condition: () -> Bool) async throws {
        // GitHub Actions でほかのテストと並んで動くと、最初の共有シートが開き終わるまでに 10 秒を超えた回があったため、それより十分に長くした見当
        let deadline = Date.now.addingTimeInterval(60)
        while !condition() {
            try #require(Date.now < deadline, "上限の時間まで待っても条件が成り立たなかった")
            try await Task.sleep(for: Self.checkInterval)
        }
    }

    /// 画面が後から変わらないことを確かめるために、check を一定の間くり返し呼ぶ。check が投げた時は、その場でやめて同じものを投げる
    private func checkRepeatedly(check: () throws -> Void) async throws {
        // 開く・閉じる動きは 1 秒かからない見当のため、動きが始まって終わるまでより長く見る回数にする
        for _ in 0..<40 {
            try check()
            try await Task.sleep(for: Self.checkInterval)
        }
    }
}
