import SwiftUI

/// アプリを開いた時に出る画面。上に振り返る年の大きな数字と写真の束の形 (RecapHomeHero)、下に写真の扱いの札 (RecapPhotoHandlingCard) と振り返りを始めるボタン (RecapHomeView) を置く。
/// 写真の扱いの札は「振り返りを見る」のすぐ上に置く (押す前に必ず目に入るようにするため。docs/PrivacyPolicy-ja.md「外国にある第三者への提供」が約束する表示)。
/// 画面に収まる時は札とボタンを下に寄せ、収まらない時 (小さい画面・大きな文字) は全体をスクロールする。ボタンだけを下に留めないのは、札を見ずにボタンを押せてしまうため。
/// AI が写真を選ぶのを待つ間は、年・束・札と上のボタンを隠し、待つ間の画面に画面を空ける。
/// 左上から設定を、開発者メニューの入ったビルド (hasDeveloperMenu) では右上から開発者メニューを開ける。色と書体はモック (documents/design/mock-2026-12-06) のページ 1 に揃える
struct RootView: View {
    /// 開発者メニューで変えて保存した調整する値 (JSON)。値は currentRecapTuning() が読む。ここに置くのは、開発者メニューで値を変えて戻った時に、この画面を描き直させて新しい値を渡すため
    @AppStorage(savedRecapTuningUserDefaultsKey) private var savedRecapTuning: Data?
    /// 振り返りを始める画面が、AI が写真を選ぶのを待つ間の画面を出しているか
    @State private var isShowingWaiting = false

    /// 振り返る年。振り返りを始める画面と、設定で評価を消す年に同じ値を使う
    private let year = recapCalendar.component(.year, from: .now)

    /// 上から、年と束・写真の扱いの札・振り返りを始める画面の中身を、1 つのスクロールに並べる。
    /// 振り返りを始める画面 (RecapHomeView) は、待つ間も同じ位置に置いたままにする (置き場所を変えると、進めている評価の状態が作り直されるため)。待つ間は画面の高さいっぱいにし、スクロールを止める
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        if !isShowingWaiting {
                            RecapHomeHero(year: year)
                                .padding(.horizontal, recapMockSideMargin)
                            // 12: 札を年と束から離し、ボタンの上のまとまりに見せる間隔の下限の見当
                            Spacer(minLength: 12)
                            RecapPhotoHandlingCard()
                                .padding(.horizontal, recapMockSideMargin)
                        }
                        RecapHomeView(sources: .live, year: year, tuning: currentRecapTuning(), isShowingWaiting: $isShowingWaiting)
                            .padding(recapMockSideMargin)
                            .frame(height: isShowingWaiting ? geometry.size.height : nil)
                    }
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDisabled(isShowingWaiting)
            }
            .foregroundStyle(RecapColor.ink.color)
            .background(RecapColor.lime.color.ignoresSafeArea())
            .tint(RecapColor.ink.color)
            // 待つ間は設定と開発者メニューを出さない (開くと画面を離れ、進めている評価が取り消されるため)
            .toolbar(isShowingWaiting ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView(store: RecapSources.live.store, year: year)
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

/// 最初の画面の上の部分。アプリの名前と、その右に重ねた写真の束 (AI が写真を選ぶのを待つ間の画面の束の、めくり始める前の形) と、振り返る年 year の大きな数字。
/// 何をするアプリかを説明の文ではなく、年と写真の束の形で伝える
struct RecapHomeHero: View {
    /// 振り返る年
    let year: Int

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
                Spacer(minLength: 12)
                ZStack {
                    // めくり始める前の束 (待つ間の画面の最初の絵と同じ形にし、押した後に束がめくられ始めるように見せる)
                    ForEach(Array(recapWaitingCards(elapsedSeconds: 0, flipSeconds: RecapTuning.standard.waitingFlipSeconds, filledSlotCount: 0, reducesMotion: true).enumerated()), id: \.offset) { _, card in
                        // 0.24: モックの四角の角の丸み (22 / 92)
                        RoundedRectangle(cornerRadius: recapHomeHeroCardSide * 0.24)
                            .fill(card.color.color)
                            .frame(width: recapHomeHeroCardSide, height: recapHomeHeroCardSide)
                            .rotationEffect(.degrees(card.rotationDegrees))
                            .offset(x: card.offsetX * recapHomeHeroCardSide, y: card.offsetY * recapHomeHeroCardSide)
                            .opacity(card.opacity)
                    }
                }
                // 24: 傾いた四角の角と、下に重ねた四角のずれの分 (束の四角の 1 辺の 0.12 倍と傾き) が名前の段からはみ出さない見当
                .padding(.trailing, 24)
                .padding(.vertical, 12)
                .accessibilityHidden(true)
            }
            Text(verbatim: String(year))
                // 132: 幅 390 の画面で 4 桁の年が左右の余白の内側いっぱいになる大きさ。-5: モックの大きな数字の字間 (-0.04em) を 132 ポイントにした値
                .font(RecapFont.unboundedBlack.font(size: 132, relativeTo: .largeTitle))
                .kerning(-5)
                .lineLimit(1)
                // 0.3: 小さい画面で文字を大きくした時も 4 桁を 1 行に収める下限の見当
                .minimumScaleFactor(0.3)
                .accessibilityHidden(true)
        }
        // 8: ナビゲーションバーと名前の間の見当
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 最初の画面の写真の束の四角の 1 辺 (ポイント)。72: モックのページ 1 の右下の四角 (92) より小さく、名前の段の高さに収まる大きさの見当
private let recapHomeHeroCardSide: CGFloat = 72

/// 写真の扱いの札。写真と写真から得た情報が Apple より外に出ないことを、4 つの項目 (AI に見せる写真は PCC へ・丸めた位置は Apple の地図のサービスへ・顔の見分けは端末の中だけ・開発者のサーバーは無い) と、プライバシーポリシーへのリンクで伝える。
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
            // ja: AI に見せる写真は Apple の「%@」へ
            item(systemImage: "sparkles", color: .pink, text: Text("Photos shown to the AI go to Apple's '\(String(localized: "Private Cloud Compute"))'"))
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

    /// 札の 1 項目。color の小さな角の丸い四角に systemImage の印を白く入れ、右に text を置く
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
