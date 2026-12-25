import SwiftUI
import UIKit

/// 押してから離すまでがこの秒数より短い操作をタップ (前後のページへ進む) とみなし、長い操作は長押し (止めている間だけ止める) とみなす。
/// 0.3: iOS の標準の長押しの判定 (UILongPressGestureRecognizer の minimumPressDuration の既定 0.5 秒) より短くし、止めたつもりの操作がページを送らないようにした見当
nonisolated let recapTapMaximumSeconds = 0.3

/// ページだけの要素 (ページのボタン RecapPage.actions と 12 選の写真の枠) を押せるようになる濃さ。これより薄い間 (ページが切り替わって要素が現れる途中) は、その場所もほかの場所と同じにページを送る・戻す。
/// 0.5: 切り替わりの進み具合 (recapTransitionProgress) が半分を過ぎた所で、要素が半分見えている。濃さが 0 より大きいだけでは、続けてタップしてページを飛ばした指が、ほぼ透明な要素を押してしまうため
nonisolated let recapPageContentTouchMinimumOpacity = 0.5

/// 振り返りの入れ物。pages を 1 ページずつ画面いっぱいに出し、上に進み具合の線を出す。
/// tuning の 1 ページを見せる秒数がたつと次のページへ進み、画面の右側のタップで次へ、左側のタップで前へ進み、長押しの間は止まる。12 選のページでは、写真の枠のタップでその枠を選び直すシートを開く。
/// ページが求めるボタン (RecapPage.actions) を画面の下に出し (行った場所を入れるかの切り替えだけは、最後のページの形の名前の行の右に出す)、最後のページでは形を選んだまとめの画像か、書き出した振り返りの動画を共有シートに渡す。pages は 1 ページ以上を渡す。
/// 設定の「音楽」が入の時は、画面が出ている間に曲を流し続け、アプリが前に出ていない間だけ曲を止める (指・長押し・シートでページの進み方を止めている間も流す)
struct RecapPlayerView: View {
    /// 振り返りのページの並び
    let pages: [any RecapPage]
    /// 振り返る年。ページの名前の行の左に出す
    let year: Int
    /// 調整する値
    let tuning: RecapTuning
    /// ページの進み方
    @State private var clock: RecapPlaybackClock
    /// 指を置いた時刻。指が離れている時は nil
    @State private var touchStartDate: Date?
    /// 共有シートに渡しているファイル (まとめの画像か振り返りの動画)。共有シートを開いている間だけ値があり、閉じると nil に戻す
    @State private var sharedFileURL: URL?
    /// 振り返りの動画を書き出しているか。書き出し中の表示 (RecapVideoExportView) を出している間だけ true
    @State private var isExportingVideo = false
    /// 動画を書き出せなかったことを伝えるアラートを出しているか
    @State private var isShowingVideoExportFailure = false
    /// 最後のページで選んでいる、まとめの画像の形
    @State private var selectedShareLayout = ShareSummaryPage.firstLayout
    /// 共有する動画とまとめの画像に、行った場所を入れるか (最後のページの切り替え)。
    /// false: 既定は入れない (owner の決定。issue #133)。選んだ値は保存せず、振り返りを開くたびに入れない側から始める。前に入れると選んだことを忘れたまま、行った場所を共有してしまわないため
    @State private var includesPlacesInShare = false
    /// 12 選の写真を入れ替えるシートに渡しているページ。シートを開いている間だけ値があり、閉じると nil に戻す
    @State private var swappingYearHighlightsPage: YearHighlightsPage?
    /// 入れ替えるシートを開いた時に選び直す枠 (12 選の中の位置。0 から)。枠のタップで開いた時はその枠、「写真を入れ替える」のボタンで開いた時は nil (先に枠を選ぶ)
    @State private var swappingYearHighlightSlotIndex: Int?
    /// ページの絵 (RecapFrameView) の、画面全体 (.global) の座標での位置と大きさ。ページのボタンの位置をページの絵の座標に直すのに使う
    @State private var recapFrameGlobalFrame: CGRect = .zero
    /// ページのボタン (RecapPage.actions) ごとの、画面全体 (.global) の座標での位置と大きさ。ボタンを出しているページで測る
    @State private var pageActionGlobalFrames: [RecapPageAction: CGRect] = [:]
    /// 閉じるボタンを押した時に呼ぶ。呼び出し側が振り返りを閉じる
    let onClose: () -> Void
    /// 12 選の写真を入れ替えた時に、入れ替えた後の 12 選の並び (写真ライブラリの識別子) を渡して呼ぶ。呼び出し側が並びを保存し、pages を作り直す
    let onSelectYearHighlights: ([String]) -> Void
    /// 12 選の選び直しの画面で、ページの写真に無い写真を写真ライブラリの識別子から読む。読めない時は nil
    let loadSwapChoiceImage: @Sendable (String) async -> CGImage?
    /// 振り返りの曲を鳴らすもの。呼び出し側が pages を作り直して渡しても、最初に受け取ったものを使い続ける (作り直すたびに曲が頭から鳴り直さないため)
    @State private var musicPlayer: any RecapMusicPlaying
    /// 設定の「音楽」。切っている時は曲を流さない
    @AppStorage(recapMusicEnabledUserDefaultsKey) private var isMusicEnabled = recapMusicEnabledByDefault
    /// アプリが前に出ているか。前に出ていない間 (別のアプリ・ホーム画面・コントロールセンター) は時計を止め、見ていないページへ進まないようにする
    @Environment(\.scenePhase) private var scenePhase

    /// year 年の pages を tuning で見せる振り返りを、startDate (既定は作った時刻) に最初のページから見せ始めたものとして始める。閉じるボタンで onClose を、12 選の写真を入れ替えた時に onSelectYearHighlights を呼び、選び直しの画面でページに無い写真を loadSwapChoiceImage で読む。曲は musicPlayer で鳴らす。
    /// initialPauseReasons を渡した時は、その理由で止めた時計で始める。
    /// 時計 (clock) は pages の数と始めた時刻から作る値で、呼び出し側に渡させないため手で書く。
    /// 呼び出し側が pages を作り直して渡しても (入れ替え・1 年のひとことが届いた時)、時計と musicPlayer は最初に作ったものを使い続ける。作り直した pages はページの数を変えない
    init(
        pages: [any RecapPage],
        year: Int,
        tuning: RecapTuning,
        // BundledRecapMusicPlayer(): アプリの画面は同梱の曲を鳴らす。差し替えるのはテストで音を出さない時だけのため、画面の呼び出し側に書かせない
        musicPlayer: any RecapMusicPlaying = BundledRecapMusicPlayer(),
        // []: アプリの画面は動いている時計で始める。止めた理由を渡すのは、指を置いている間・シートを開いている間の曲をテストで確かめる時だけ (テストからは指を置く・シートを開く操作を起こせないため)
        initialPauseReasons: Set<RecapPlaybackPauseReason> = [],
        // .now: アプリの画面は開いた時刻に最初のページから始める。前の時刻を渡すのは、途中のページを出した画面を撮るテスト (RecapScreenshotTests) だけ (テストからはページを送る操作を起こせないため)
        startDate: Date = .now,
        onClose: @escaping () -> Void,
        onSelectYearHighlights: @escaping ([String]) -> Void,
        loadSwapChoiceImage: @escaping @Sendable (String) async -> CGImage?
    ) {
        self.pages = pages
        self.year = year
        self.tuning = tuning
        self.onClose = onClose
        self.onSelectYearHighlights = onSelectYearHighlights
        self.loadSwapChoiceImage = loadSwapChoiceImage
        var clock = RecapPlaybackClock(pageCount: pages.count, startDate: startDate)
        for reason in initialPauseReasons {
            clock.pause(reason: reason, now: .now)
        }
        _clock = State(initialValue: clock)
        _musicPlayer = State(initialValue: musicPlayer)
    }

    /// 毎コマの時刻から今のページと秒数を決めて描き、その上に進み具合の線・閉じるボタン・ページのボタンを重ねる。最後のページでは形を選ぶ一覧も重ねる
    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: clock.isPaused)) { context in
            let position = clock.position(now: context.date, pageDurationSeconds: tuning.pageDurationSeconds)
            ZStack(alignment: .top) {
                // ページの絵は画面の端から端まで描き、上の線とボタンだけを安全な領域の内側に置く
                GeometryReader { geometry in
                    if pages.indices.contains(position.pageIndex) {
                        RecapFrameView(pages: pages, position: position, tuning: tuning, size: geometry.size)
                            .contentShape(Rectangle())
                            .onGeometryChange(for: CGRect.self) {
                                $0.frame(in: .global)
                            } action: {
                                recapFrameGlobalFrame = $0
                            }
                            .gesture(pageGesture(size: geometry.size, pageIndex: position.pageIndex))
                            .accessibilityIdentifier("recap_page_\(position.pageIndex + 1)")
                    }
                }
                .ignoresSafeArea()
                if pages.indices.contains(position.pageIndex), let sharePage = pages[position.pageIndex] as? ShareSummaryPage {
                    GeometryReader { geometry in
                        RecapShareLayoutPicker(
                            page: sharePage,
                            includesPlaces: includesPlacesInShare,
                            screenSize: geometry.size,
                            elapsedSeconds: min(position.elapsedSeconds, recapMotionFinishedSeconds(tuning: tuning)),
                            motionSeconds: recapMotionFinishedSeconds(tuning: tuning),
                            selectedLayout: $selectedShareLayout
                        )
                        if sharePage.actions.contains(.toggleSharedPlaces) {
                            pageActionButton(action: .toggleSharedPlaces, pageIndex: position.pageIndex)
                                .recapShareToggleRowPlacement(screenSize: geometry.size)
                        }
                    }
                    .ignoresSafeArea()
                    .opacity(recapPageActionOpacity(pages: pages, position: position, tuning: tuning))
                }
                if pages.indices.contains(position.pageIndex) {
                    let page = pages[position.pageIndex]
                    // 14: モックの進み具合の線とページの名前の行の間
                    VStack(spacing: 14) {
                        progressBar(position: position, page: page)
                        HStack(spacing: 0) {
                            // ja: 写真で振り返る %@
                            Text("Photo Recap \(String(year))")
                            // 8: アプリの名前とページの名前が詰まって 1 つの語に見えないための最小の間
                            Spacer(minLength: 8)
                            // ページの番号 (2 桁。モックの「01 枚数」) とページの名前。名前は pageName で訳す
                            Text(verbatim: "\(String(format: "%02d", position.pageIndex + 1)) \(String(localized: page.pageName))")
                            Button {
                                onClose()
                            } label: {
                                // ja: 閉じる
                                Label("Close", systemImage: "xmark")
                                    .labelStyle(.iconOnly)
                                    // 44: 押せる範囲を Apple の Human Interface Guidelines の最小 (44 × 44 ポイント) にする。印だけでは 18 ポイントしかなく押しにくい
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("recap_close")
                        }
                        // 12: モックのページの名前の行の大きさ
                        .font(RecapFont.zenKakuGothicNewBlack.font(size: 12))
                        // 0.96: モックの行の letter-spacing (0.08em) を 12 ポイントで
                        .kerning(0.96)
                        .lineLimit(1)
                        .foregroundStyle(page.chromeColor.color)
                        // 44 ポイントのボタンで行が高くなる分を、線との間に入れない。20: 12 ポイントの文字の 1 行 (約 17 ポイント) が切れずに入る高さ
                        .frame(height: 20)
                    }
                    .padding(.horizontal, recapMockSideMargin)
                    // 8: 安全な領域の上の端 (状態表示の下) に線が付きすぎない最小の見当
                    .padding(.top, 8)
                }
                if pages.indices.contains(position.pageIndex) {
                    // 10: 2 つのボタンが 1 つに見えず、文字の入る幅を減らしすぎない間の見当。切り替えはここに並べず、形の名前の行の右に置く (ShareSummaryPage.toggleRowFrame)
                    HStack(spacing: 10) {
                        ForEach(pages[position.pageIndex].actions.filter { $0 != .toggleSharedPlaces }, id: \.self) { action in
                            pageActionButton(action: action, pageIndex: position.pageIndex)
                        }
                    }
                    .opacity(recapPageActionOpacity(pages: pages, position: position, tuning: tuning))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, recapMockSideMargin)
                    // 16: 安全な領域の下の端 (ホームインジケータの上) からボタンを離す見当
                    .padding(.bottom, 16)
                }
            }
        }
        .overlay {
            if isExportingVideo {
                RecapVideoExportView(
                    pages: recapVideoPages(recapPages: pages, includesPlaces: includesPlacesInShare),
                    tuning: tuning,
                    musicURL: recapVideoMusicURL(isMusicEnabled: isMusicEnabled),
                    onFinish: { finishVideoExport(outcome: $0) }
                )
            }
        }
        .statusBarHidden()
        // ja: 動画を作れませんでした
        .alert("Couldn't make the video", isPresented: $isShowingVideoExportFailure) {
            // ja: OK
            Button("OK", role: .cancel) {}
                .accessibilityIdentifier("recap_video_failed_ok")
        } message: {
            // ja: 作り終わるまでこの画面を開いたまま、もう一度試してください。続く時は iPhone の空き容量を確かめてください。
            Text("Keep this screen open until it's done and try again. If it keeps happening, check that your iPhone has free storage.")
        }
        .recapShareSheet(sharedFileURL: $sharedFileURL) {
            clock.resume(reason: .sharing, now: .now)
        }
        .sheet(
            isPresented: Binding(
                get: { swappingYearHighlightsPage != nil },
                set: { isPresented in
                    if !isPresented {
                        swappingYearHighlightsPage = nil
                    }
                }
            ),
            onDismiss: {
                clock.resume(reason: .swappingYearHighlights, now: .now)
            }
        ) {
            if let swappingYearHighlightsPage {
                YearHighlightSwapView(page: swappingYearHighlightsPage, initialSlotIndex: swappingYearHighlightSlotIndex) { assetLocalIdentifiers in
                    onSelectYearHighlights(assetLocalIdentifiers)
                    self.swappingYearHighlightsPage = nil
                } onCancel: {
                    self.swappingYearHighlightsPage = nil
                } loadImage: { [loadSwapChoiceImage] assetLocalIdentifier in
                    await loadSwapChoiceImage(assetLocalIdentifier)
                }
            }
        }
        // 曲はアプリが前に出ているかだけに合わせて止める・続ける。時計が止まっているか (clock.isPaused) を見ないのは、指を置くたびに曲を止め・鳴らし直さないため
        .onAppear {
            updateRecapMusic(musicPlayer: musicPlayer, isMusicEnabled: isMusicEnabled, isRecapShowing: true, isSceneInactive: clock.isSceneInactive, volume: tuning.musicVolume)
        }
        .onChange(of: clock.isSceneInactive) { _, isSceneInactive in
            updateRecapMusic(musicPlayer: musicPlayer, isMusicEnabled: isMusicEnabled, isRecapShowing: true, isSceneInactive: isSceneInactive, volume: tuning.musicVolume)
        }
        .onDisappear {
            updateRecapMusic(musicPlayer: musicPlayer, isMusicEnabled: isMusicEnabled, isRecapShowing: false, isSceneInactive: clock.isSceneInactive, volume: tuning.musicVolume)
        }
        .onChange(of: scenePhase) { _, newScenePhase in
            // 指を置いたままアプリが後ろへ回ると指を離した通知が来ないため、置いた時刻もここで捨てる (指の理由は changeScene が外す)
            touchStartDate = nil
            clock.changeScene(isActive: newScenePhase == .active, now: .now)
        }
    }

    /// page の、最後のページで選んでいる形 (selectedShareLayout) と、行った場所を入れるかの切り替え (includesPlacesInShare) のまとめの画像を書き出し、時計を止めて共有シートを開く。共有シートを閉じると共有の理由を外す (recapShareSheet の onFinish)。
    /// 押した時に書き出すのは、共有シートに渡す画像を押した時の形に固定するため。書き出せない時は何もしない
    private func shareSummaryImage(page: ShareSummaryPage) {
        guard
            let fileURL = try? writeRecapShareImage(
                layout: selectedShareLayout,
                page: page,
                includesPlaces: includesPlacesInShare,
                tuning: tuning,
                directory: .temporaryDirectory,
                fileName: "\(sharedRecapFilePrefix)page-\(selectedShareLayout.rawValue).png"
            )
        else { return }
        clock.pause(reason: .sharing, now: .now)
        sharedFileURL = fileURL
    }

    /// 時計を止めて、振り返りの動画の書き出し (RecapVideoExportView) を始める。動画に入れるページは、書き出しを始めた時の切り替え (includesPlacesInShare) で決まる
    private func startVideoExport() {
        clock.pause(reason: .exportingVideo, now: .now)
        isExportingVideo = true
    }

    /// 書き出しの表示を消す。書き出せた時は動画の共有シートを開き、書き出せなかった時はそのことを伝え、取り消した時は最後のページに戻るだけにする
    private func finishVideoExport(outcome: RecapVideoExportOutcome) {
        isExportingVideo = false
        switch outcome {
        case .exported(let fileURL):
            clock.pause(reason: .sharing, now: .now)
            sharedFileURL = fileURL
        case .failed:
            isShowingVideoExportFailure = true
        case .cancelled:
            break
        }
        clock.resume(reason: .exportingVideo, now: .now)
    }

    /// page の 12 選を選び直すシートを、slotIndex の枠 (nil の時は先に枠を選ぶ画面) から開き、開いている間は時計を止める (シートを閉じると sheet の onDismiss が理由を外す)
    private func openYearHighlightSwap(page: YearHighlightsPage, slotIndex: Int?) {
        clock.pause(reason: .swappingYearHighlights, now: .now)
        swappingYearHighlightSlotIndex = slotIndex
        swappingYearHighlightsPage = page
    }

    /// pageIndex のページが求める操作 action のボタンの見た目。ページの絵の上に重ね、共有する画像には入れない。
    /// 指の操作はボタンでは受けず、ページの絵の指の操作 (pageGesture) がボタンの位置 (pageActionGlobalFrames) で受けて performPageAction を呼ぶ。
    /// SwiftUI の Button だった時、simtunnel の simulator でボタンのまん中を押してもシートが開かず、ページも変わらないことがあったため (issue #88。原因は確かめていない)。
    /// ページの絵の指の操作は、置いた時に時計を止めるため、押している間は TimelineView が描き直さない。ページを送るタップはこの経路で毎回効いていた
    /// VoiceOver では、ボタンとして読み上げ、ダブルタップで performPageAction を呼ぶ
    private func pageActionButton(action: RecapPageAction, pageIndex: Int) -> some View {
        Group {
            switch action {
            case .swapYearHighlight:
                // ja: 写真を入れ替える
                Text("Swap a photo")
                    .modifier(RecapCapsuleButtonLabel(style: .outlined))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("recap_swap_year_highlight")
            case .shareSummaryImage:
                // ja: 画像を共有
                // モックの白い台は載せない。台が画面の下に重い白い塊を作り、上の札が浮いて寂しく見えたため (Carbon の見た目のレビューの指摘)
                Label("Share image", systemImage: "photo")
                    .modifier(RecapCapsuleButtonLabel(style: .filled))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("recap_share_summary_image")
            case .shareVideo:
                // ja: 動画を共有
                Label("Share video", systemImage: "video")
                    .modifier(RecapCapsuleButtonLabel(style: .filled))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("recap_share_video")
            case .toggleSharedPlaces:
                RecapSharePlacesToggle(isOn: includesPlacesInShare, foregroundColor: pages[pageIndex].foregroundColor)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    // ja: 行った場所も入れる
                    .accessibilityLabel(Text("Include places"))
                    .accessibilityAddTraits(.isToggle)
                    .accessibilityIdentifier("recap_share_includes_places")
            }
        }
        .lineLimit(1)
        // 0.7: 文字の大きさの設定を上げた時も、2 つ並べたボタンの文字が 1 行に収まるまで縮められる見当
        .minimumScaleFactor(0.7)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { performPageAction(action: action, pageIndex: pageIndex) }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            pageActionGlobalFrames[action] = $0
        }
        .allowsHitTesting(false)
        // xxxLarge: ボタンが 1 行・52 ポイントの高さに収まる上限。これより大きい設定ではボタンが 2 行になり、ページ 5 の写真の格子に重なるため
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// pageIndex のページのボタン action を押した時の操作。12 選のページでは選び直すシートを枠を選ぶ画面から開き、最後のページでは選んでいる形のまとめの画像を共有するか、振り返りの動画の書き出しを始めるか、共有するものに行った場所を入れるかを切り替える。
    /// pageIndex のページが action に合うページでない時は何もしない
    private func performPageAction(action: RecapPageAction, pageIndex: Int) {
        guard pages.indices.contains(pageIndex) else { return }
        switch action {
        case .swapYearHighlight:
            guard let page = pages[pageIndex] as? YearHighlightsPage else { return }
            openYearHighlightSwap(page: page, slotIndex: nil)
        case .shareSummaryImage:
            guard let page = pages[pageIndex] as? ShareSummaryPage else { return }
            shareSummaryImage(page: page)
        case .shareVideo:
            startVideoExport()
        case .toggleSharedPlaces:
            includesPlacesInShare.toggle()
        }
    }

    /// ページの数だけ区切った進み具合の線。見終えたページと、今のページの見せた秒数の分を page (今のページ) の chromeColor で描き、残りを page の文字の色を薄くして描く
    private func progressBar(position: RecapPlaybackPosition, page: any RecapPage) -> some View {
        // 4: モックの線の間
        HStack(spacing: 4) {
            ForEach(pages.indices, id: \.self) { pageIndex in
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // 2: モックの線の角の丸み
                        RoundedRectangle(cornerRadius: 2).fill(page.foregroundColor.color.opacity(page.progressTrackOpacity))
                        RoundedRectangle(cornerRadius: 2).fill(page.chromeColor.color)
                            .frame(width: geometry.size.width * recapPageProgress(pageIndex: pageIndex, position: position, pageDurationSeconds: tuning.pageDurationSeconds))
                    }
                }
                // 4: モックの線の太さ
                .frame(height: 4)
            }
        }
    }

    /// 指を置いた時に止め、離した時に指の理由を外す。離した時の操作は recapTouchTarget で決め、見えているページのボタンの上で触れて離したならそのボタンの操作を、
    /// 12 選のページの写真の枠の上の短いタップならページを送らずにその枠を選び直すシートを開き、それ以外は画面 (大きさ size) の右半分なら次へ、左半分なら前へ進む (RecapPlaybackClock.endTouch)。
    /// 指を置いたままアプリが後ろへ回った時は onChange(of: scenePhase) が置いた時刻を捨てていて、その後に届く離した通知では何もしない
    private func pageGesture(size: CGSize, pageIndex: Int) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard touchStartDate == nil else { return }
                touchStartDate = .now
                clock.pause(reason: .touching, now: .now)
            }
            .onEnded { value in
                let now = Date.now
                guard let touchStartDate else { return }
                self.touchStartDate = nil
                guard pages.indices.contains(pageIndex) else {
                    clock.endTouch(action: .none, now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                    return
                }
                let page = pages[pageIndex]
                switch recapTouchTarget(
                    page: page,
                    startLocation: value.startLocation,
                    location: value.location,
                    size: size,
                    pressedSeconds: now.timeIntervalSince(touchStartDate),
                    actionFrames: pageActionGlobalFrames.mapValues { $0.offsetBy(dx: -recapFrameGlobalFrame.minX, dy: -recapFrameGlobalFrame.minY) },
                    // 指を置いた時にページの進み方を止めているため、今の位置の濃さは触れた時の濃さと同じ
                    contentOpacity: recapPageActionOpacity(pages: pages, position: clock.position(now: now, pageDurationSeconds: tuning.pageDurationSeconds), tuning: tuning)
                ) {
                case .pageAction(let action):
                    clock.endTouch(action: .none, now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                    performPageAction(action: action, pageIndex: pageIndex)
                case .yearHighlightSlot(let slotIndex):
                    clock.endTouch(action: .none, now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                    if let page = page as? YearHighlightsPage {
                        openYearHighlightSwap(page: page, slotIndex: slotIndex)
                    }
                case .page(let action):
                    clock.endTouch(action: action, now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                }
            }
    }
}

/// 共有に渡したファイルを消し、sharedFileURL (共有シートに渡しているファイル) を nil に戻す。ファイルが既に無い時も nil に戻す。
/// 共有しても取りやめても呼ぶ (共有に渡したファイルは共有シートを閉じたら消す決まり。.claude/rules/keep-photo-data-within-apple.md)
func removeSharedRecapFile(sharedFileURL: Binding<URL?>) {
    if let fileURL = sharedFileURL.wrappedValue {
        try? FileManager.default.removeItem(at: fileURL)
    }
    sharedFileURL.wrappedValue = nil
}

extension View {
    /// sharedFileURL に値が入ると、そのファイルを渡す共有シートをこの画面の上に開く。共有を終えた時・取りやめた時に、ファイルを消して sharedFileURL を nil に戻し、onFinish を呼ぶ
    func recapShareSheet(sharedFileURL: Binding<URL?>, onFinish: @escaping () -> Void) -> some View {
        background {
            RecapShareSheet(fileURL: sharedFileURL.wrappedValue) {
                removeSharedRecapFile(sharedFileURL: sharedFileURL)
                onFinish()
            }
        }
    }
}

/// fileURL に値がある間、そのファイルを渡す共有シート (UIActivityViewController) を開く、何も描かない部品。共有を終えた時・取り消した時に onFinish を呼び、呼び出し側が fileURL を nil に戻す。
/// ShareLink を使わないのは、ShareLink は共有シートを開いている間の状態を返さず、開いている間だけ時計を止められないため。
/// SwiftUI の sheet に入れずに UIKit で開くのは、UIActivityViewController は「画像を保存」「ビデオを保存」の後に自分で閉じ、sheet も閉じる操作をすると、下の振り返りの画面まで閉じるため (issue #176)
struct RecapShareSheet: UIViewControllerRepresentable {
    /// 共有するファイル。共有シートを開かない時は nil
    let fileURL: URL?
    /// 共有を終えた時・取り消した時に呼ぶ
    let onFinish: () -> Void

    /// 共有シートを開く元にする、何も描かない画面を作る
    func makeUIViewController(context: Context) -> RecapShareSheetPresenter {
        RecapShareSheetPresenter()
    }

    /// fileURL を渡す。共有シートは自分で閉じるため、ここでは閉じない
    func updateUIViewController(_ uiViewController: RecapShareSheetPresenter, context: Context) {
        uiViewController.onFinish = onFinish
        uiViewController.fileURL = fileURL
        uiViewController.openShareSheetIfNeeded()
    }
}

/// 共有シートを上に開く、何も描かない画面。fileURL に値が入ってから nil に戻るまでに、共有シートを開くのも onFinish を呼ぶのも 1 回だけにする
final class RecapShareSheetPresenter: UIViewController {
    /// 共有するファイル。共有シートを開かない時は nil。共有のたびに nil を挟むため、前と同じ場所のファイルでももう一度開ける
    var fileURL: URL? {
        didSet {
            if fileURL == nil {
                openedFileURL = nil
            }
        }
    }
    /// 共有を終えた時・取り消した時に呼ぶ
    var onFinish: () -> Void = {}
    /// 共有シートを開いたファイル。fileURL の共有シートをまだ開いていない時は nil
    private var openedFileURL: URL?

    /// 画面に出る前に fileURL を渡されていた時は、出た時に開く
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        openShareSheetIfNeeded()
    }

    /// 画面に出ていて、fileURL の共有シートをまだ開いていなければ開く
    func openShareSheetIfNeeded() {
        guard let fileURL, fileURL != openedFileURL, viewIfLoaded?.window != nil else { return }
        openedFileURL = fileURL
        let activityViewController = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        activityViewController.completionWithItemsHandler = { [onFinish, weak activityViewController] activityType, completed, _, _ in
            // 選んだ共有先の画面 (「ファイルに保存」等) だけを取り消した時は、共有シートが開いたまま残り、続けて別の共有先を選べるため、まだ終わりにしない
            if activityType != nil, !completed, let activityViewController, activityViewController.presentingViewController != nil, !activityViewController.isBeingDismissed {
                return
            }
            // UIKit は、終わりを知らせた後に共有シートが閉じる時にも、もう一度知らせることがある
            activityViewController?.completionWithItemsHandler = nil
            onFinish()
        }
        present(activityViewController, animated: true)
    }
}

/// 振り返りの画面から指を離した時に、ページをどうするか
nonisolated enum RecapTouchAction: Equatable, Sendable {
    /// 次のページへ進む
    case showNextPage
    /// 前のページへ戻る
    case showPreviousPage
    /// ページを変えない (長押しで止めていただけ)
    case none
}

/// 幅 width の画面の横の位置 touchX から、pressedSeconds 秒置いて離した指の操作を返す。
/// recapTapMaximumSeconds 秒より短い時はタップとみなし、右半分 (真ん中を含む) なら次へ、左半分なら前へ。それ以上の時は長押しとみなしてページを変えない
nonisolated func recapTouchAction(touchX: Double, width: Double, pressedSeconds: Double) -> RecapTouchAction {
    guard pressedSeconds < recapTapMaximumSeconds else {
        return .none
    }
    return touchX >= width / 2 ? .showNextPage : .showPreviousPage
}

/// 振り返りの画面を指で触って離した時に、何をするか
nonisolated enum RecapTouchTarget: Equatable, Sendable {
    /// ページのボタン (RecapPage.actions の 1 つ) を押した
    case pageAction(RecapPageAction)
    /// 12 選のページの写真の枠 (12 選の中の位置。0 から) を押した
    case yearHighlightSlot(Int)
    /// ページを送る・戻す・変えない (recapTouchAction)
    case page(RecapTouchAction)
}

/// page (今のページ。ページの絵の大きさ size) の上の startLocation で触れ、location で離した (どちらもページの絵の座標) 時の操作。pressedSeconds は押していた秒数。
/// contentOpacity は触れた時のページだけの要素 (ページのボタンと 12 選の写真の枠) の濃さで、recapPageContentTouchMinimumOpacity 以上の時だけ要素を押せる。
/// page のボタン (操作ごとの位置 actionFrames はページの絵の座標。page に無い操作の位置は使わない) の上で触れた時は SwiftUI の Button と同じく、
/// 同じボタンの上で離せば押していた長さにかかわらずそのボタンを返し、外 (隣のボタンを含む) で離せば recapTouchAction の .none (何もしない) を返す。
/// それ以外は、短いタップ (recapTapMaximumSeconds 秒より短い) なら 12 選のページの写真の枠の上でその枠を、ほかは recapTouchAction を返し、長押しは recapTouchAction (ページを変えない) を返す。
/// ボタンは写真の枠とページを送る操作より優先する。要素がまだ薄い間 (ページが切り替わって要素が現れる途中) は、ボタンと写真の枠の場所もほかの場所と同じに扱う
nonisolated func recapTouchTarget(
    page: any RecapPage, startLocation: CGPoint, location: CGPoint, size: CGSize, pressedSeconds: Double, actionFrames: [RecapPageAction: CGRect], contentOpacity: Double
) -> RecapTouchTarget {
    let contentIsTouchable = contentOpacity >= recapPageContentTouchMinimumOpacity
    if contentIsTouchable, let action = page.actions.first(where: { actionFrames[$0]?.contains(startLocation) == true }) {
        return actionFrames[action]?.contains(location) == true ? .pageAction(action) : .page(.none)
    }
    guard pressedSeconds < recapTapMaximumSeconds else {
        return .page(recapTouchAction(touchX: location.x, width: size.width, pressedSeconds: pressedSeconds))
    }
    if contentIsTouchable, let page = page as? YearHighlightsPage, let slotIndex = yearHighlightSlotIndex(location: location, count: page.highlights.count, size: size) {
        return .yearHighlightSlot(slotIndex)
    }
    return .page(recapTouchAction(touchX: location.x, width: size.width, pressedSeconds: pressedSeconds))
}

/// 進み具合の線のうち、pageIndex のページの区切りの埋まり具合 (0〜1)。position より前のページは 1、後のページは 0、今のページは見せた秒数の割合
nonisolated func recapPageProgress(pageIndex: Int, position: RecapPlaybackPosition, pageDurationSeconds: Double) -> Double {
    if pageIndex < position.pageIndex {
        return 1
    }
    if pageIndex > position.pageIndex {
        return 0
    }
    return min(position.elapsedSeconds / max(pageDurationSeconds, minimumRecapPageDurationSeconds), 1)
}

/// pages の position の時点の、今のページのボタン (RecapPage.actions) の濃さ (0〜1)。
/// ページが切り替わる間は、今のページだけの要素 (RecapFrameAppearance.contentOpacity) と同じ進み具合で現れ、前のページの絵の上にボタンだけが先に出ないようにする
nonisolated func recapPageActionOpacity(pages: [any RecapPage], position: RecapPlaybackPosition, tuning: RecapTuning) -> Double {
    recapFrameAppearance(pages: pages, position: position, tuning: tuning).contentOpacity
}

#Preview {
    RecapPlayerView(
        pages: [
            PhotoCountPage(year: 2026, photoCount: 1_234),
            MonthlyPhotoCountPage(year: 2026, monthlyCounts: sampleRecapMonthlyPhotoCounts),
        ],
        year: 2026,
        tuning: .standard,
        onClose: {},
        onSelectYearHighlights: { _ in },
        loadSwapChoiceImage: { _ in nil }
    )
}
