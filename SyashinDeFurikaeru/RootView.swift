import SwiftUI

/// アプリを開いた時に出る画面。上に振り返る年の大きな数字と写真の束の形 (RecapHomeHero)、下に写真の扱いの札 (RecapPhotoHandlingCard) と振り返りを始めるボタン (RecapHomeView) を置く。
/// 写真の扱いの札は「振り返りを見る」のすぐ上に置く (押す前に必ず目に入るようにするため。docs/PrivacyPolicy-ja.md「外国にある第三者への提供」が約束する表示)。
/// 画面に収まる時は札とボタンを下に寄せ、収まらない時 (小さい画面・大きな文字) は全体をスクロールする (待つ間の画面も同じ)。ボタンだけを下に留めないのは、札を見ずにボタンを押せてしまうため。
/// AI が写真を選ぶのを待つ間は、年・束・札と上のボタンを隠し、待つ間の画面に画面を空ける。
/// 左上から設定を、開発者メニューの入ったビルド (hasDeveloperMenu) では右上から開発者メニューを開ける。色と書体はモック (documents/design/mock-2026-12-06) のページ 1 に揃える
struct RootView: View {
    /// 開発者メニューで変えて保存した調整する値 (JSON)。値は currentRecapTuning() が読む。ここに置くのは、開発者メニューで値を変えて戻った時に、この画面を描き直させて新しい値を渡すため
    @AppStorage(savedRecapTuningUserDefaultsKey) private var savedRecapTuning: Data?
    /// 振り返りを始める画面が、AI が写真を選ぶのを待つ間の画面を出しているか
    @State private var isShowingWaiting = false

    /// 振り返る年。振り返りを始める画面と、設定で評価を消す年に同じ値を使う
    private let year = recapCalendar.component(.year, from: .now)

    /// 年と束・写真の扱いの札・振り返りを始める画面の中身 (RecapHomeScreenLayout) を 1 つのスクロールに置く。
    /// 待つ間は待つ間の画面を画面の高さいっぱいに描き、小さい画面で大きな文字の時に収まらない分はスクロールで「やめる」まで届くようにする
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    RecapHomeScreenLayout(hero: RecapHomeLaunchingHero(year: year), isShowingWaiting: isShowingWaiting, waitingMinHeight: geometry.size.height) {
                        RecapHomeView(sources: .live, year: year, tuning: currentRecapTuning(), isShowingWaiting: $isShowingWaiting)
                    }
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .foregroundStyle(RecapColor.ink.color)
            .background(RecapColor.lime.color.ignoresSafeArea())
            .tint(RecapColor.ink.color)
            // 待つ間は設定と開発者メニューを出さない (開くと画面を離れ、進めている評価が取り消されるため)
            .toolbar(isShowingWaiting ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView(store: RecapSources.live.store, photoFacesStore: RecapSources.live.photoFacesStore, year: year)
                    } label: {
                        // ja: 設定
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("open_settings")
                }
                if hasDeveloperMenu {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            DeveloperMenuView()
                        } label: {
                            // ja: 開発者メニュー
                            Label("Developer Menu", systemImage: "hammer")
                        }
                        .accessibilityIdentifier("debug_open_developer_menu")
                    }
                }
            }
        }
    }
}

/// 最初の画面のスクロールの中身。待つ間でない時は上から年と束 hero (アプリでは RecapHomeLaunchingHero)・写真の扱いの札 (RecapPhotoHandlingCard)・ボタン buttons を並べ、待つ間 (isShowingWaiting) は buttons (待つ間の画面を出している) だけを、高さ waitingMinHeight 以上で描く。
/// buttons は待つ間も同じ位置に置いたままにする (置き場所を変えると、RecapHomeView が進めている評価の状態が作り直されるため)。画像の書き出しと高さを測るテストも、この並びにボタンの見本を入れて描く
struct RecapHomeScreenLayout<Hero: View, Buttons: View>: View {
    /// 上の年と束。画像の書き出しでは、動きの決まった時点の絵 (RecapHomeHero) を渡す
    let hero: Hero
    /// AI が写真を選ぶのを待つ間の画面を出しているか
    let isShowingWaiting: Bool
    /// 待つ間に buttons に使わせる最低の高さ (ポイント。スクロールの見える高さ)
    let waitingMinHeight: CGFloat
    /// 振り返りを始めるボタン。待つ間は待つ間の画面
    @ViewBuilder let buttons: Buttons

    /// 年と束・札・ボタンを縦に並べ、待つ間はボタンの場所だけを残す
    var body: some View {
        VStack(spacing: 0) {
            if !isShowingWaiting {
                hero
                    .padding(.horizontal, recapMockSideMargin)
                // 12: 札を年と束から離し、ボタンの上のまとまりに見せる間隔の下限の見当
                Spacer(minLength: 12)
                RecapPhotoHandlingCard()
                    .padding(.horizontal, recapMockSideMargin)
            }
            RecapAtLeastHeightLayout(minHeight: isShowingWaiting ? waitingMinHeight : nil) {
                buttons
                    // 待つ間は余白を置かない (待つ間の画面は画面いっぱいに描くため)
                    .padding(isShowingWaiting ? 0 : recapMockSideMargin)
            }
        }
    }
}

/// 中身に高さ minHeight を提案し、中身がそれより高さを要る時 (小さい画面で大きな文字の時) は中身の高さを採る並べ方。minHeight が nil の時は高さを提案せず中身の高さにする。
/// .frame(height:) と違い、高さが足りない時に中身を画面の高さに押し込めず、スクロールの中で下へ伸ばす
struct RecapAtLeastHeightLayout: Layout {
    /// 中身に提案する高さ (ポイント)。nil の時は提案しない
    let minHeight: CGFloat?

    /// 幅は提案のまま、高さは minHeight と中身が要る高さの大きい方
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: minHeight)) ?? .zero
        return CGSize(width: proposal.width ?? size.width, height: max(size.height, minHeight ?? 0))
    }

    /// 中身を bounds いっぱいに置く
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// 最初の画面の写真の束の 1 枚 (角の丸い四角)。ずれは束の四角の 1 辺を 1 とした割合
nonisolated struct RecapHomeHeroCard: Equatable, Sendable {
    /// 四角の色
    let color: RecapColor
    /// 束の真ん中からの横のずれ (右が正)
    let offsetX: Double
    /// 束の真ん中からの縦のずれ (下が正)
    let offsetY: Double
    /// 傾き (度。時計回りが正)
    let rotationDegrees: Double
    /// 濃さ (0〜1)
    let opacity: Double
}

/// 束に積み終えた四角の、上から順の置き方 (横のずれ, 縦のずれ, 傾き)。
/// 3 枚: 束に見える最少の枚数。ずれと傾きは、下の四角の角が上の四角の後ろから少しずつ見える見当
private nonisolated let recapHomeHeroCardPoses: [(offsetX: Double, offsetY: Double, rotationDegrees: Double)] = [
    (0, 0, -6),
    (0.06, 0.05, 5),
    (0.12, 0.1, 14),
]

/// 最初の画面の束の四角が 1 枚ずつ落ちてくる、最初の四角が落ち始める秒数・次の四角までの秒数・1 枚が落ちきるまでの秒数。
/// 0.3: 年の数字が数え上がり始めてから束が動き出す間・0.18: 1 枚ずつ積まれていると分かる間隔・0.4: 落ちて弾むのが目で追える長さの見当
private nonisolated let recapHomeHeroCardDrop = (startSeconds: 0.3, intervalSeconds: 0.18, durationSeconds: 0.4)

/// 最初の画面が出てから経過の秒数 elapsedSeconds の時の写真の束を、下に描く四角から順に返す。
/// 下の四角から 1 枚ずつ、束の上の外から落ちてきて少し弾んで積まれ (落ちる前は見えない)、積み終えた後は束がゆっくり揺れ続ける。
/// 動きを控える設定 (reducesMotion) の時は、積み終えた形で止める
nonisolated func recapHomeHeroCards(elapsedSeconds: Double, reducesMotion: Bool) -> [RecapHomeHeroCard] {
    let elapsed = reducesMotion ? 0 : max(elapsedSeconds, 0)
    return recapHomeHeroCardPoses.indices.reversed().map { depth in
        let pose = recapHomeHeroCardPoses[depth]
        // 奥の束 (depth の大きい方) から順に落ちる
        let dropProgress =
            reducesMotion
            ? 1
            : min(max((elapsed - recapHomeHeroCardDrop.startSeconds - Double(recapHomeHeroCardPoses.count - 1 - depth) * recapHomeHeroCardDrop.intervalSeconds) / recapHomeHeroCardDrop.durationSeconds, 0), 1)
        return RecapHomeHeroCard(
            color: recapWaitingPalette[depth % recapWaitingPalette.count],
            offsetX: pose.offsetX,
            // 3: 束の上の外 (名前の段の上) から落ちてくる距離の見当 (四角の 1 辺の 3 倍)
            offsetY: pose.offsetY - (1 - recapEaseOutBack(progress: dropProgress)) * 3,
            // 3 度・1.2: 止まった絵に見えず、束の形は崩れない揺れの大きさと速さの見当
            rotationDegrees: pose.rotationDegrees + 3 * sin(elapsed * 1.2 + Double(depth)) * dropProgress,
            opacity: dropProgress > 0 ? 1 : 0
        )
    }
}

/// 最初の画面が出てから経過の秒数 elapsedSeconds の時に出す年の数字。year - 26 から数え上がり、0.9 秒で year に着く (終わりに近いほどゆっくり)。動きを控える設定 (reducesMotion) の時は初めから year。
/// 26: 2000 年代から今年まで数え上がって見える幅の見当。0.9: 束が積み終わる (約 1.06 秒) より少し前に数字が止まる見当
nonisolated func recapHomeLaunchYear(year: Int, elapsedSeconds: Double, reducesMotion: Bool) -> Int {
    guard !reducesMotion else { return year }
    let remaining = 1 - min(max(elapsedSeconds, 0) / 0.9, 1)
    return year - Int((26 * remaining * remaining).rounded())
}

/// 「振り返りを見る」の現れる動きが終わる秒数 (最初の画面が出てから)。3.3: 弾んで現れ終える 1.3 秒から、脈打つのが目に入りうるさくならない 2 秒の後
nonisolated let recapHomeLaunchButtonMotionSeconds = 3.3

/// 最初の画面が出てから経過の秒数 elapsedSeconds の時の、「振り返りを見る」の大きさの倍率。
/// 1 秒から 0.3 秒で 0.9 倍から弾んで 1 倍になり、そこから recapHomeLaunchButtonMotionSeconds まで少し脈打って 1 倍で止まる。初めから 0.9 倍で出しておく (現れきる前でも押せるようにするため)。動きを控える設定 (reducesMotion) の時は 1 倍のまま
nonisolated func recapHomeLaunchButtonScale(elapsedSeconds: Double, reducesMotion: Bool) -> Double {
    guard !reducesMotion else { return 1 }
    let elapsed = max(elapsedSeconds, 0)
    // 1・0.3: 束が積み終わるのに合わせて最後に現れる始まりと長さの見当。0.9: 見えていて押せる大きさで、弾んだと分かる差
    guard elapsed >= 1.3 else { return 0.9 + 0.1 * recapEaseOutBack(progress: min(max((elapsed - 1) / 0.3, 0), 1)) }
    guard elapsed < recapHomeLaunchButtonMotionSeconds else { return 1 }
    // 0.03・2π×1.5: 脈の大きさと 1 秒に 1.5 回の速さの見当 (1.3 秒から recapHomeLaunchButtonMotionSeconds までの 2 秒で 3 回脈打つ)
    return 1 + 0.03 * sin((elapsed - 1.3) * 2 * .pi * 1.5)
}

/// 写真の束 cards (下に描く四角から順) を、1 辺 side ポイントの角の丸い四角で重ねて描く
struct RecapHomeHeroCardStack: View {
    /// 下に描く四角から順の束
    let cards: [RecapHomeHeroCard]
    /// 四角の 1 辺 (ポイント)
    let side: CGFloat

    /// cards の順に四角を重ね、ずれを side 倍して置く
    var body: some View {
        ZStack {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                // 0.24: モックの写真の四角の角の丸み (22 / 92) に近い割合
                RoundedRectangle(cornerRadius: side * 0.24)
                    .fill(card.color.color)
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(card.rotationDegrees))
                    .offset(x: card.offsetX * side, y: card.offsetY * side)
                    .opacity(card.opacity)
            }
        }
    }
}

/// 最初の画面の上の部分。アプリの名前と、その右に重ねた写真の束と、振り返る年 year の大きな数字。
/// 何をするアプリかを説明の文ではなく、年と写真の束の形で伝える。画面が出てから経過の秒数 elapsedSeconds と動きを控えるか reducesMotion だけで絵が決まる (画像の書き出しで確かめるため)。
/// 年の数字が数え上がり、束の四角が 1 枚ずつ落ちて弾んで積まれ、その後も束がゆっくり揺れる
struct RecapHomeHero: View {
    /// 振り返る年
    let year: Int
    /// 画面が出てからの秒数
    let elapsedSeconds: Double
    /// 端末の「視差効果を減らす」の設定が入っているか
    let reducesMotion: Bool

    /// 上の段に名前と写真の束、下の段に年の数字を、モックのページ 1 の見出しと大きな数字の並びで描く
    var body: some View {
        // 4: 名前の段と年の数字を 1 つのまとまりに見せる間隔の見当
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                // ja: 写真で振り返る
                Text("Photo Recap")
                    // 26: モックのページの見出しの大きさ
                    .font(RecapFont.zenKakuGothicNewBlack.font(size: 26, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                // 12: 名前と束がくっついて見えない間隔の下限の見当
                Spacer(minLength: 12)
                RecapHomeHeroCardStack(cards: recapHomeHeroCards(elapsedSeconds: elapsedSeconds, reducesMotion: reducesMotion), side: recapHomeHeroCardSide)
                    // 24: 傾いた四角の角と、下に重ねた四角のずれの分 (束の四角の 1 辺の 0.12 倍と傾き) が名前の段からはみ出さない見当
                    .padding(.trailing, 24)
                    // 12: 傾いた四角の上下の角が年の数字とナビゲーションバーに重ならない見当
                    .padding(.vertical, 12)
                    .accessibilityHidden(true)
            }
            Text(verbatim: String(recapHomeLaunchYear(year: year, elapsedSeconds: elapsedSeconds, reducesMotion: reducesMotion)))
                // 132: 幅 390 の画面で 4 桁の年が左右の余白の内側いっぱいになる大きさ。-5: モックの大きな数字の字間 (-0.04em) を 132 ポイントにした値
                .font(RecapFont.unboundedBlack.font(size: 132, relativeTo: .largeTitle))
                .kerning(-5)
                .monospacedDigit()
                .lineLimit(1)
                // 0.3: 小さい画面で文字を大きくした時も 4 桁を 1 行に収める下限の見当
                .minimumScaleFactor(0.3)
                // 数え上がる途中の数字は読み上げず、今年の数字だけを読み上げる
                .accessibilityLabel(Text(verbatim: String(year)))
        }
        // 8: ナビゲーションバーと名前の間の見当
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 最初の画面の動きを数え始める時刻。数え始めた時刻 current があればそのまま返し、無ければアプリが前に出た (scenePhase が active の) 時に now を返す。それ以外は nil (まだ数え始めない)。
/// 画面ができた時に数え始めると、起動の画面が出ている間に年の数え上げと束が落ちる動きが終わり、利用者に見えなかったため (2026-12-11 に余った Mac の simulator の録画で、最初に見えたコマが動きの終わりの絵だった)
nonisolated func recapHomeLaunchStartDate(current: Date?, scenePhase: ScenePhase, now: Date) -> Date? {
    current ?? (scenePhase == .active ? now : nil)
}

/// 最初の画面の上の部分 (RecapHomeHero) を、画面が見え始めた時刻 (recapHomeLaunchStartDate) からの秒数で描き直し続ける。揺れが続くため、画面に出ている間は描き直す。見え始める前は動きの初めの絵で止めておく
struct RecapHomeLaunchingHero: View {
    /// 振り返る年
    let year: Int
    /// 画面が見え始めた時刻。見え始める前は nil
    @State private var appearedDate: Date?
    /// 端末の「視差効果を減らす」の設定
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// アプリが前に出ているか
    @Environment(\.scenePhase) private var scenePhase

    /// 動きを控える時と見え始める前は描き直さず、そうでない時は時計に合わせて描き直す
    var body: some View {
        TimelineView(.animation(paused: reducesMotion || appearedDate == nil)) { context in
            RecapHomeHero(year: year, elapsedSeconds: appearedDate.map { context.date.timeIntervalSince($0) } ?? 0, reducesMotion: reducesMotion)
        }
        .onChange(of: scenePhase, initial: true) { _, scenePhase in
            appearedDate = recapHomeLaunchStartDate(current: appearedDate, scenePhase: scenePhase, now: .now)
        }
    }
}

/// 最初の画面の写真の束の四角の 1 辺 (ポイント)。72: モックのページ 1 の右下の四角 (92) より小さく、名前の段の高さに収まる大きさの見当
private let recapHomeHeroCardSide: CGFloat = 72

/// 写真の扱いの札。写真と写真から得た情報が Apple より外に出ないことを、4 つの項目 (審査する写真は PCC へ・丸めた位置は Apple の地図のサービスへ・顔の見分けは端末の中だけ・開発者のサーバーは無い) と、プライバシーポリシーへのリンクで伝える。
/// 伝える中身は docs/PrivacyPolicy-ja.md と .claude/rules/keep-photo-data-within-apple.md に合わせる
struct RecapPhotoHandlingCard: View {
    /// 見出し・4 つの項目・リンクを、黒い角の丸い台 (モックの 1 年のまとめのカード) に並べる
    var body: some View {
        // 10: 見出し・項目・リンクを 1 枚の札に見せる間隔の見当
        VStack(alignment: .leading, spacing: 10) {
            // ja: 写真は Apple の外に出ません
            Text("Your photos stay with Apple")
                // 16: モックの 1 年のまとめのカードの見出しより一段小さく、札の項目より目立つ大きさ
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
                .foregroundStyle(RecapColor.lime.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // ja: 審査する写真は Apple の「%@」へ
            item(systemImage: "sparkles", color: .pink, text: Text("Photos to be judged go to Apple's '\(String(localized: "Private Cloud Compute"))'"))
            // ja: 地名のための約 1 km に丸めた位置は Apple の地図のサービスへ
            item(systemImage: "map.fill", color: .blue, text: Text("Locations rounded to about 1 km go to Apple's map service for place names"))
            // ja: 顔の見分けはこの iPhone の中だけ
            item(systemImage: "faceid", color: .lavender, text: Text("Faces are told apart only on this iPhone"))
            // ja: 開発者のサーバーはありません
            item(systemImage: "xmark.icloud.fill", color: .orange, text: Text("There's no developer server"))
            // ja: プライバシーポリシー
            Link("Privacy Policy", destination: privacyPolicyURL)
                // 13: 項目の文と同じ大きさで、太字と下線でリンクと見分ける
                .font(RecapFont.zenKakuGothicNewBlack.font(size: 13, relativeTo: .footnote))
                .underline()
                .foregroundStyle(RecapColor.lime.color)
                .accessibilityIdentifier("home_privacy_policy")
        }
        .foregroundStyle(RecapColor.white.color)
        // 16: モックの 1 年のまとめのカードの内側の余白
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 22: モックのカードの角の丸み
        .background(RoundedRectangle(cornerRadius: 22).fill(RecapColor.ink.color))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home_photo_handling")
    }

    /// 札の 1 項目。color の小さな角の丸い四角に systemImage の印を白 (薄い紫の地の時は読みやすい黒) で入れ、右に text を置く
    private func item(systemImage: String, color: RecapColor, text: Text) -> some View {
        // 10: 印と文を 1 つの項目に見せる間隔の見当
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                // 12: 13 ポイントの文の横に置く印の大きさ
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(color == .lavender ? RecapColor.ink.color : RecapColor.white.color)
                // 24: 文の 1 行の高さに収まる印の台の大きさ
                .frame(width: 24, height: 24)
                // 7: 24 ポイントの台が角の丸い四角に見える丸み (モックの四角の割合 0.24 から近い値)
                .background(RoundedRectangle(cornerRadius: 7).fill(color.color))
                .accessibilityHidden(true)
            text
                // 13: モックの 1 年のひとことの本文より一段小さく、4 つの項目が小さい画面で札に収まる大きさ
                .font(RecapFont.zenKakuGothicNewMedium.font(size: 13, relativeTo: .footnote))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    RootView()
}
