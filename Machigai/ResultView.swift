import SwiftUI
import UIKit
import StoreKit

struct ResultView: View {
    let puzzles: [Puzzle]
    let results: [QuestionResult]
    var onHome: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var store: Store
    @Environment(\.requestReview) private var requestReview
    @State private var viewActive = true
    @State private var displayedSeconds: Double = 0
    @State private var stampsShown = 0
    @State private var cardsShown = false
    @State private var shareImage: UIImage? = nil
    @State private var showShare = false

    private var total: Double { results.reduce(0) { $0 + $1.seconds } }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    Text("今日の結果")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.sub)
                        .padding(.top, 28)
                    Text(String(format: "%.1f", displayedSeconds) + "秒")
                        .font(.system(size: 52, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 6)
                    HStack(spacing: 14) {
                        ForEach(0..<results.count, id: \.self) { i in
                            if i < stampsShown {
                                StampView(kind: results[i].hintUsed ? .clearedWithHint : .cleared)
                                    .transition(.scale.combined(with: .opacity))
                            } else {
                                StampView(kind: .upcoming)
                            }
                        }
                    }
                    .padding(.top, 20)
                    if results.contains(where: \.hintUsed) {
                        Text("輪だけの印は、ヒントを使った問題です")
                            .font(.system(size: 13)).foregroundStyle(Theme.sub)
                            .padding(.top, 10)
                    }
                    if cardsShown {
                        VStack(spacing: 12) {
                            ForEach(0..<puzzles.count, id: \.self) { i in
                                answerCard(i)
                            }
                        }
                        .padding(.top, 24)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                    }
                    Button {
                        shareImage = ShareCardView.renderImage(puzzle: ShareCardView.sharePuzzle(), totalSeconds: total, results: results)
                        if shareImage != nil { showShare = true }
                    } label: {
                        Text("シェアする")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
                    }
                    .buttonStyle(PressableButtonStyle(filled: true))
                    .padding(.top, 28)
                    Button { onHome() } label: {
                        Text("ホームへ")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(RoundedRectangle(cornerRadius: 14).stroke(Theme.ink, lineWidth: 1.5))
                    }
                    .buttonStyle(PressableButtonStyle(filled: false))
                    .padding(.top, 12)
                    .padding(.bottom, 100)
                }
                .padding(.horizontal, 20)
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showShare) {
            if let shareImage {
                ActivityView(items: [shareImage])
            }
        }
        .onAppear {
            viewActive = true
            runSequence()
        }
        .onDisappear { viewActive = false }
    }

    private func answerCard(_ i: Int) -> some View {
        let p = puzzles[i]
        return HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text(p.displayBase)
                    .font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.ink)
                    .frame(width: 52, height: 52)
                Text("→").foregroundStyle(Theme.sub)
                ZStack {
                    Text(p.displayOdd)
                        .font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.ink)
                        .frame(width: 52, height: 52)
                    ZStack {
                        Circle().stroke(Theme.vermillion, lineWidth: 2)
                        Circle().stroke(Theme.vermillion, lineWidth: 2).padding(4)
                    }.frame(width: 52, height: 52)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("第\(i + 1)問 ― \(p.pair.note)")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink)
                Text(String(format: "%.1f秒", results[i].seconds))
                    .font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.sub)
            }
            Spacer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
        .shadow(color: Theme.border.opacity(0.35), radius: 8, y: 3)
    }

    private func runSequence() {
        // Count-up 0.7s easeOut (instant when Reduce Motion)
        if reduceMotion {
            displayedSeconds = total
        } else {
            let start = Date()
            Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { timer in
                let t = min(Date().timeIntervalSince(start) / 0.7, 1.0)
                let eased = 1 - pow(1 - t, 3)
                displayedSeconds = total * eased
                if t >= 1 { timer.invalidate() }
            }
        }
        Task {
            for i in 0..<results.count {
                try? await Task.sleep(nanoseconds: 70_000_000)
                withAnimation(reduceMotion ? Motion.fade(true) : Motion.stamp) { stampsShown = i + 1 }
            }
            if stampsShown == results.count, results.count > 0 {
                Feedback.success(settings)
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
            withAnimation(Motion.fade(reduceMotion)) { cardsShown = true }
            // Ad check runs only after the result sequence has played out (~1.2s),
            // so an interstitial never covers the count-up / stamp moment.
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard viewActive else { return }
            let adShown = AdService.shared.onResultShown()
            // Review prompt: plan conditions, and never right after an ad.
            if !adShown { ReviewPrompter.maybeRequest(store: store, request: requestReview) }
        }
    }
}

/// App Review prompt per PLAN-V3: cumulative >= 3 daily clears, >= 2 played days,
/// after a daily result screen, never right after an ad. Own 120-day spacing on top
/// of the system throttle. Counters live in UserDefaults (no save-format migration).
enum ReviewPrompter {
    static func noteDailyClear() {
        let d = UserDefaults.standard
        d.set(d.integer(forKey: "dailyClearsTotal") + 1, forKey: "dailyClearsTotal")
    }

    static func maybeRequest(store: Store, request: RequestReviewAction) {
        let d = UserDefaults.standard
        guard d.integer(forKey: "dailyClearsTotal") >= 3 else { return }
        guard store.data.totalPlayDays >= 2 else { return }
        let last = d.double(forKey: "lastReviewPromptTs")
        if last > 0, Date().timeIntervalSince1970 - last < 120 * 24 * 3600 { return }
        d.set(Date().timeIntervalSince1970, forKey: "lastReviewPromptTs")
        Task { @MainActor in request() }
    }
}


struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
