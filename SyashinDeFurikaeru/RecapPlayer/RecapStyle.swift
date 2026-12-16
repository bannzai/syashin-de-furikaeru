import CoreText
import SwiftUI
import UIKit

/// 振り返りのページと最初の画面で使う色。値は owner が決めたモック (documents/design/mock-2026-12-06/index.html) の style と同じにする。
/// ページと画面は色の値を直接書かず、ここの色だけを使う
nonisolated extension RecapColor {
    /// 黒。明るいページの文字・ページ 4 と 6 の背景
    static let ink = RecapColor(hex: 0x0B0B0B)
    /// 白。暗いページの文字・ページ 5 の背景
    static let white = RecapColor(hex: 0xFFFFFF)
    /// 黄緑。ページ 1 と最初の画面の背景・暗いページの強調
    static let lime = RecapColor(hex: 0xC6F432)
    /// 青。ページ 2 の背景
    static let blue = RecapColor(hex: 0x2B2BF0)
    /// 桃色。いちばん多い月の数字と棒とタイル・1 年のひとことの札・ページ 6 の進み具合の線
    static let pink = RecapColor(hex: 0xFF3EA5)
    /// 薄紫。ページ 6 の 2 つ目の札
    static let lavender = RecapColor(hex: 0xC4A8FF)
    /// 緑。写真が無い時の四角の色の 1 つ
    static let green = RecapColor(hex: 0x3EE651)
    /// 橙。ページ 7 の背景
    static let orange = RecapColor(hex: 0xFF6A1F)
    /// 黄。写真が無い時の四角の色の 1 つ
    static let yellow = RecapColor(hex: 0xFFD23E)
    /// 青緑。写真が無い時の四角の色の 1 つ
    static let teal = RecapColor(hex: 0x19C2C2)
    /// 黒に近い灰色。ページ 6 のまとめのカードの台
    static let card = RecapColor(hex: 0x17171A)

    /// 写真を読めなかった時に写真の場所へ出す四角の色。モックが写真の場所に置いた色の順
    static let photoPlaceholders: [RecapColor] = [.pink, .blue, .lime, .orange, .lavender, .green, .yellow, .teal]

    /// 0xRRGGBB の 16 進の値から作る。モックの style の色 (#RRGGBB) と同じ書き方で値を突き合わせられるようにするため、memberwise initializer とは別に置く
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// background の地に書く文字の色として、黒 (ink) と白 (white) のうち、地との明るさの比 (WCAG 2 のコントラスト比) が大きい方を返す。
/// 地の色が枚数などで変わる面で、どの地でも文字を読めるようにするため
nonisolated func recapReadableTextColor(background: RecapColor) -> RecapColor {
    recapContrastRatio(color: background, otherColor: .ink) >= recapContrastRatio(color: background, otherColor: .white) ? .ink : .white
}

/// color と otherColor の明るさの比 (1〜21)。WCAG 2 の contrast ratio の式 (https://www.w3.org/TR/WCAG22/#dfn-contrast-ratio ) で、2 つを入れ替えても同じ値
nonisolated func recapContrastRatio(color: RecapColor, otherColor: RecapColor) -> Double {
    // 0.05: WCAG 2 の式が明るさに足す値 (画面の映り込みの見込み)
    (max(recapRelativeLuminance(color: color), recapRelativeLuminance(color: otherColor)) + 0.05) / (min(recapRelativeLuminance(color: color), recapRelativeLuminance(color: otherColor)) + 0.05)
}

/// color の相対的な明るさ (0〜1)。WCAG 2 の relative luminance の式 (https://www.w3.org/TR/WCAG22/#dfn-relative-luminance ) で、sRGB の成分を線形の値に戻して重みを掛けて足す
nonisolated func recapRelativeLuminance(color: RecapColor) -> Double {
    // 0.04045・12.92・0.055・1.055・2.4: sRGB の成分を線形の値に戻す式の定数。0.2126・0.7152・0.0722: 赤・緑・青の重み (どちらも WCAG 2 の式のまま)
    func linear(component: Double) -> Double {
        component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(component: color.red) + 0.7152 * linear(component: color.green) + 0.0722 * linear(component: color.blue)
}

/// アプリに同梱した書体 (出どころとライセンスは assets/CREDITS.md)。rawValue は書体のファイルの PostScript 名で、ファイル名 (拡張子 .ttf を除く) も同じにしてある
nonisolated enum RecapFont: String, CaseIterable, Sendable {
    /// 英数字の大きな数字に使う Unbounded の Black
    case unboundedBlack = "Unbounded-Black"
    /// 日本語の見出しとボタンに使う Zen Kaku Gothic New の Black
    case zenKakuGothicNewBlack = "ZenKakuGothicNew-Black"
    /// 日本語の本文 (講評) に使う Zen Kaku Gothic New の Medium
    case zenKakuGothicNewMedium = "ZenKakuGothicNew-Medium"

    /// size ポイントの SwiftUI の書体。文字の大きさの設定 (Dynamic Type) で変わらない。振り返りのページは画面の大きさに合わせて配置を決めるため、こちらを使う。
    /// 例外は入れ物がページに重ねるボタン (RecapCapsuleButtonLabel) で、設定に合わせて変わる (上限は入れ物が決める)
    func font(size: CGFloat) -> Font {
        .custom(rawValue, fixedSize: size)
    }

    /// 標準の文字の大きさの設定で size ポイントになり、利用者の文字の大きさの設定 (Dynamic Type) に合わせて textStyle と同じ割合で大きさが変わる SwiftUI の書体。
    /// 最初の画面のように、文字が大きくなっても配置が崩れない画面で使う
    func font(size: CGFloat, relativeTo textStyle: Font.TextStyle) -> Font {
        .custom(rawValue, size: size, relativeTo: textStyle)
    }
}

/// アプリに同梱した書体 (RecapFont) を、このプロセスの中で名前で引けるように登録する。
/// 登録済みの書体をもう一度登録しようとした時のエラーは無視する (起動のたびと、テストから何度呼んでも同じ状態になるようにするため)。
/// Info.plist の UIAppFonts で登録しないのは、このプロジェクトは Info.plist を build setting から作っていて、配列の値を書けないため
func registerRecapFonts() {
    for recapFont in RecapFont.allCases {
        guard let url = Bundle.main.url(forResource: recapFont.rawValue, withExtension: "ttf") else { continue }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

/// text を font の書体・size ポイント・字間 kerning ポイントで 1 行に描いた時の幅 (ポイント)。書体を引けない時は 0
func recapTextWidth(text: String, font: RecapFont, size: CGFloat, kerning: CGFloat) -> CGFloat {
    guard let uiFont = UIFont(name: font.rawValue, size: size) else { return 0 }
    return (text as NSString).size(withAttributes: [.font: uiFont, .kern: kerning]).width
}

/// font の書体の size ポイントの文字を、行の高さが文字の大きさの lineHeightRatio 倍 (CSS の line-height) になるように描く時の、SwiftUI の lineSpacing (行の間に足す高さ)。
/// SwiftUI の行の高さは書体の行の高さ (UIFont.lineHeight) に lineSpacing を足したもののため、書体の行の高さを引く
func recapLineSpacing(font: RecapFont, size: CGFloat, lineHeightRatio: CGFloat) -> CGFloat {
    guard let uiFont = UIFont(name: font.rawValue, size: size) else { return 0 }
    return max(size * lineHeightRatio - uiFont.lineHeight, 0)
}

/// text を font の書体で、字間を大きさの kerningRatio 倍にして 1 行に描く時に、幅 width に収まる大きさ (ポイント)。
/// maximumSize で収まる時は maximumSize を返し、収まらない時は幅に収まるところまで小さくする (大きな数字を折り返さず、左右も切らないため)
func recapFittingFontSize(text: String, font: RecapFont, maximumSize: CGFloat, kerningRatio: CGFloat, width: CGFloat) -> CGFloat {
    let measured = recapTextWidth(text: text, font: font, size: maximumSize, kerning: maximumSize * kerningRatio)
    guard measured > width, measured > 0 else { return maximumSize }
    // 0.98: 計った幅と描いた幅の端数の違いで最後の 1 文字が切れないための余り
    return maximumSize * width / measured * 0.98
}

/// 数え上がりの最後に見せる finalText の、数え上がりの途中のどの数字よりも幅の広い文字列。finalText の数字をどれも、font の書体でいちばん幅の広い数字に置き換える (区切りの記号はそのまま)。
/// Unbounded の数字は幅がそろっておらず (例: 1 は 8 より細い)、最後の数字だけで大きさを決めると、途中の数字 (111,111 に対する 88,888 等) が幅からはみ出すため。
/// 途中の数字は最後の数字より桁が多くならないため、桁ごとにいちばん広い数字を置けば、どの途中の数字もこの幅に収まる
func recapReservedNumberText(finalText: String, font: RecapFont) -> String {
    String(
        finalText.map { character in
            // 100: 数字どうしの幅を比べるだけの大きさで、どの大きさでも順は同じ。"0": 書体を引けず幅が全部 0 の時の数字 (どの数字でも幅は同じ 0)
            character.isNumber
                ? Character((0...9).map(String.init).max { recapTextWidth(text: $0, font: font, size: 100, kerning: 0) < recapTextWidth(text: $1, font: font, size: 100, kerning: 0) } ?? "0")
                : character
        }
    )
}

/// 1 行に収める大きな数字。text を Unbounded の Black で、幅 width に収まる大きさ (maximumSize を超えない) で描く。
/// 大きさは今見せている text ではなく、数え上がりの最後に見せる finalText の桁でいちばん幅の広い数字を並べた文字列 (recapReservedNumberText) で決める (数え上がる間に大きさが変わらず、途中の数字も幅からはみ出さないようにするため)
struct RecapBigNumberText: View {
    /// 今見せる文字 (数え上がりの途中の数字)
    let text: String
    /// 数え上がりの最後に見せる文字。大きさはこの文字の桁に、いちばん幅の広い数字を並べた文字列が幅に収まるように決める
    let finalText: String
    /// 収まる時の大きさ (ポイント)。モックの数字の大きさ
    let maximumSize: CGFloat
    /// 数字を収める幅 (ポイント)
    let width: CGFloat
    /// 文字の色
    let color: Color

    /// finalText の桁の、いちばん幅の広い数字の並びが width に収まる大きさで、text を 1 行に描く
    var body: some View {
        let size = recapBigNumberFontSize(finalText: finalText, maximumSize: maximumSize, width: width)
        Text(verbatim: text)
            .font(RecapFont.unboundedBlack.font(size: size))
            .kerning(size * recapBigNumberKerningRatio)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// 大きな数字の字間を、文字の大きさの何倍にするか。-0.04: モックのページ 1 の枚数の letter-spacing (-0.04em)
nonisolated let recapBigNumberKerningRatio: CGFloat = -0.04

/// 大きな数字 (RecapBigNumberText) の文字の大きさ (ポイント)。数え上がりの最後に見せる finalText の桁でいちばん幅の広い数字を並べた文字列 (recapReservedNumberText) が、
/// 幅 width に収まる大きさで、maximumSize を超えない。数字の横に文を置くページも、この大きさで数字の幅を計る
func recapBigNumberFontSize(finalText: String, maximumSize: CGFloat, width: CGFloat) -> CGFloat {
    recapFittingFontSize(text: recapReservedNumberText(finalText: finalText, font: .unboundedBlack), font: .unboundedBlack, maximumSize: maximumSize, kerningRatio: recapBigNumberKerningRatio, width: width)
}

/// text を大きな数字 (RecapBigNumberText) と同じ書体・字間で、fontSize ポイントで描いた時の幅 (ポイント)。数字の横に置く文の位置を決めるのに使う
func recapBigNumberWidth(text: String, fontSize: CGFloat) -> CGFloat {
    recapTextWidth(text: text, font: .unboundedBlack, size: fontSize, kerning: fontSize * recapBigNumberKerningRatio)
}

/// character を font の書体の字の形にし、縦と横を別々に伸ばして frame いっぱいの大きさにした輪郭。線を横に thickening ポイントずつ、縦にその 6 分の 1 ずつ外と内へ太らせ、0 や 6 の穴の幅を狭くする (太らせた後も frame いっぱいの大きさのまま)。書体を引けない時・書体に字が無い時・空白のように輪郭の無い字の時は空
nonisolated func recapGlyphPath(character: Character, font: RecapFont, frame: CGRect, thickening: CGFloat) -> Path {
    let characters = Array(String(character).utf16)
    var glyphs = [CGGlyph](repeating: 0, count: characters.count)
    // 1000: 輪郭の端数の丸めが目立たない大きさ。この後で frame の大きさに直すため、返す輪郭の大きさは変わらない
    guard let uiFont = UIFont(name: font.rawValue, size: 1000),
        CTFontGetGlyphsForCharacters(uiFont as CTFont, characters, &glyphs, characters.count),
        let glyphPath = CTFontCreatePathForGlyph(uiFont as CTFont, glyphs[0], nil)
    else { return Path() }
    let bounds = glyphPath.boundingBoxOfPath
    // 空白のように輪郭の無い字では、伸ばす倍率を決められない
    guard !bounds.isEmpty else { return Path() }
    // 6: 縦も横と同じだけ太らせると、6 の右の切れ目がつぶれて 8 に見えた。6 分の 1 なら切れ目が残る (4 通りの太さを描いて見比べた)
    let verticalRatio: CGFloat = 6
    let innerFrame = frame.insetBy(dx: thickening, dy: thickening / verticalRatio)
    // 書体の輪郭は上が正、SwiftUI の絵は下が正の向きのため、縦を裏返す
    let path = Path(glyphPath)
        .applying(
            CGAffineTransform(translationX: innerFrame.minX, y: innerFrame.maxY)
                .scaledBy(x: innerFrame.width / bounds.width, y: -innerFrame.height / bounds.height)
                .translatedBy(x: -bounds.minX, y: -bounds.minY)
        )
    guard thickening > 0 else { return path }
    // 角を丸くつなぐ: とがらせると、2 や 7 の鋭い角が frame の外へ出る
    return path.union(
        path.applying(CGAffineTransform(scaleX: 1, y: verticalRatio))
            .strokedPath(StrokeStyle(lineWidth: thickening * 2, lineJoin: .round))
            .applying(CGAffineTransform(scaleX: 1, y: 1 / verticalRatio))
    )
}

/// モックの画面の幅 (ポイント)。モックの文字の大きさ・余白は幅 390 の画面での値のため、画面の幅をこの値で割った倍率を掛けて使う
nonisolated let recapMockScreenWidth: CGFloat = 390

/// モックの画面の左右の余白 (幅 390 の画面でのポイント)
nonisolated let recapMockSideMargin: CGFloat = 22

/// ページの左右の余白 (画面の幅を 1 とした割合)
nonisolated let recapPageSideInset: Double = recapMockSideMargin / recapMockScreenWidth

/// ページの左右の余白の内側の幅 (画面の幅を 1 とした割合)
nonisolated let recapPageContentWidth: Double = 1 - recapPageSideInset * 2

/// size の画面で、モックの幅 390 の画面の mockPoints ポイントにあたる大きさ (ポイント)
nonisolated func recapScaled(mockPoints: CGFloat, size: CGSize) -> CGFloat {
    mockPoints * size.width / recapMockScreenWidth
}

/// 振り返りのボタンの文字を、モックの角の丸いボタンの形にする飾り。style で黒く塗るか、黒い縁取りにするかを選ぶ
struct RecapCapsuleButtonLabel: ViewModifier {
    /// ボタンの塗り方
    enum Style {
        /// 黒く塗り、文字は白 (モックの共有のページのボタン)
        case filled
        /// 黒い縁取りで、文字は黒 (モックの 12 選のページの「写真を入れ替える」)
        case outlined
    }

    /// ボタンの塗り方
    let style: Style
    /// ボタンを押せるか (Button の .disabled が false にする)。押せない時は薄く描く
    @Environment(\.isEnabled) private var isEnabled

    /// 文字をモックの書体にし、幅いっぱいの角の丸いボタンの形に囲む。押せない時は薄く描く
    func body(content: Content) -> some View {
        content
            // 16: モックのボタンの文字の大きさ。最初の画面と振り返りのページ 5・7 の両方で、文字の大きさの設定 (Dynamic Type) に合わせて変える (標準のボタンと同じ)
            .font(RecapFont.zenKakuGothicNewBlack.font(size: 16, relativeTo: .headline))
            .foregroundStyle((style == .filled ? RecapColor.white : RecapColor.ink).color)
            .frame(maxWidth: .infinity)
            // 52: モックのボタンの高さ。文字が大きくなった時はボタンも高くする
            .frame(minHeight: 52)
            .background {
                switch style {
                case .filled:
                    Capsule().fill(RecapColor.ink.color)
                case .outlined:
                    // 2: モックのボタンの縁の太さ
                    Capsule().strokeBorder(RecapColor.ink.color, lineWidth: 2)
                }
            }
            .contentShape(Capsule())
            // 0.4: 押せない時の薄さ。色を明示しているため標準のボタンの薄い表示が効かず、押せる時と同じ見た目で押しても反応しないことを避ける。振り返りの読み込みと 1 年のひとことの依頼を待つ間だけ出る状態で、文字が読める濃さを残す見当
            .opacity(isEnabled ? 1 : 0.4)
    }
}
