import SwiftUI

/// 押してから離すまでがこの秒数より短い操作をタップ (前後のページへ進む) とみなし、長い操作は長押し (止めている間だけ止める) とみなす。
/// 0.3: iOS の標準の長押しの判定 (UILongPressGestureRecognizer の minimumPressDuration の既定 0.5 秒) より短くし、止めたつもりの操作がページを送らないようにした見当
private let recapTapMaximumSeconds = 0.3

/// 振り返りの入れ物。pages を 1 ページずつ画面いっぱいに出し、上に進み具合の線を出す。
/// tuning の 1 ページを見せる秒数がたつと次のページへ進み、画面の右側のタップで次へ、左側のタップで前へ進み、長押しの間は止まる。
/// 今のページを画像にして共有シートに渡せる。pages は 1 ページ以上を渡す
struct RecapPlayerView: View {
    /// 振り返りのページの並び
    let pages: [any RecapPage]
    /// 調整する値
    let tuning: RecapTuning
    /// ページの進み方
    @State private var clock: RecapPlaybackClock
    /// 指を置いた時刻。指が離れている時は nil
    @State private var touchStartDate: Date?
    /// 今のページを書き出した画像のファイル。書き出す前と書き出せなかった時は nil
    @State private var shareImageURL: URL?
    /// 振り返りを閉じる
    @Environment(\.dismiss) private var dismiss

    /// pages を tuning で見せる振り返りを、作った時刻から最初のページで始める。
    /// 時計 (clock) は pages の数と始めた時刻から作る値で、呼び出し側に渡させないため手で書く
    init(pages: [any RecapPage], tuning: RecapTuning) {
        self.pages = pages
        self.tuning = tuning
        _clock = State(initialValue: RecapPlaybackClock(pageCount: pages.count, startDate: .now))
    }

    /// 毎コマの時刻から今のページと秒数を決めて描き、その上に進み具合の線・閉じるボタン・共有のボタンを重ねる
    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: nil, paused: clock.isPaused)) { context in
                let position = clock.position(now: context.date, pageDurationSeconds: tuning.pageDurationSeconds)
                ZStack(alignment: .top) {
                    if pages.indices.contains(position.pageIndex) {
                        RecapFrameView(pages: pages, position: position, tuning: tuning, size: geometry.size)
                            .contentShape(Rectangle())
                            .gesture(pageGesture(width: geometry.size.width))
                            .accessibilityIdentifier("recap_page_\(position.pageIndex + 1)")
                    }
                    VStack(spacing: 12) {
                        progressBar(position: position)
                        HStack {
                            if let shareImageURL {
                                // ja: このページを共有
                                ShareLink(item: shareImageURL) {
                                    Label("Share this page", systemImage: "square.and.arrow.up")
                                }
                                .accessibilityIdentifier("recap_share_page")
                            }
                            Spacer()
                            Button {
                                dismiss()
                            } label: {
                                // ja: 閉じる
                                Label("Close", systemImage: "xmark")
                                    .labelStyle(.iconOnly)
                            }
                            .accessibilityIdentifier("recap_close")
                        }
                        .font(.headline)
                        .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .task(id: position.pageIndex) {
                    shareImageURL = nil
                    guard pages.indices.contains(position.pageIndex) else { return }
                    shareImageURL = try? writeRecapPageImage(
                        page: pages[position.pageIndex],
                        tuning: tuning,
                        directory: .temporaryDirectory,
                        fileName: "photo-recap-page-\(position.pageIndex + 1).png"
                    )
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .background(Color.black)
        .statusBarHidden()
    }

    /// ページの数だけ区切った進み具合の線。見終えたページは白く、今のページは見せた秒数の分だけ白くなる
    private func progressBar(position: RecapPlaybackPosition) -> some View {
        HStack(spacing: 4) {
            ForEach(pages.indices, id: \.self) { pageIndex in
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.35))
                        Capsule().fill(.white)
                            .frame(width: geometry.size.width * recapPageProgress(pageIndex: pageIndex, position: position, pageDurationSeconds: tuning.pageDurationSeconds))
                    }
                }
                // 3: 画面の上の端で細い線に見え、指で触れずに済む太さ
                .frame(height: 3)
            }
        }
    }

    /// 指を置いた時に止め、離した時に動かし直す。置いてから離すまでが短い時は、画面の幅 width の右半分なら次へ、左半分なら前へ進む
    private func pageGesture(width: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard touchStartDate == nil else { return }
                touchStartDate = .now
                clock.pause(now: .now)
            }
            .onEnded { value in
                let now = Date.now
                clock.resume(now: now)
                if let touchStartDate, now.timeIntervalSince(touchStartDate) < recapTapMaximumSeconds {
                    if value.location.x >= width / 2 {
                        clock.showNextPage(now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                    } else {
                        clock.showPreviousPage(now: now, pageDurationSeconds: tuning.pageDurationSeconds)
                    }
                }
                touchStartDate = nil
            }
    }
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

#Preview {
    RecapPlayerView(
        pages: [
            PhotoCountPage(year: 2026, photoCount: 1_234),
            MonthlyPhotoCountPage(year: 2026, monthlyCounts: sampleRecapMonthlyPhotoCounts),
        ],
        tuning: .standard
    )
}
