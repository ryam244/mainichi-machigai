import SwiftUI

// MARK: - Free play (difficulty select / ladder, endless)

struct FreePlayView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    var onClose: () -> Void = {}
    @State private var mode: String? = nil   // "easy" | "normal" | "hard" | "ladder"
    @State private var puzzle: Puzzle? = nil
    @State private var stamp = false
    @State private var showNext = false
    @State private var start = Date()
    @State private var misses = 0
    @State private var ladderStep = 0
    @State private var seed: UInt64 = UInt64(Date().timeIntervalSince1970)

    var body: some View {
        VStack(spacing: 0) {
                HStack {
                    Text(mode == nil ? "フリープレイ" : modeTitle)
                        .font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.sub)
                    Spacer()
                    Button { onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.ink)
                    }.buttonStyle(PressableButtonStyle(filled: false))
                }
                .padding(.top, 8)
                if let mode {
                    playArea(mode: mode)
                } else {
                    menu
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 68)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    private var menu: some View {
        VStack(spacing: 12) {
            Text("難易度を選んで、何問でもどうぞ")
                .font(.system(size: 14)).foregroundStyle(Theme.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            ForEach([("easy", "やさしい", 1), ("normal", "ふつう", 2), ("hard", "むずかしい", 3)], id: \.0) { m in
                modeRow(m.0, m.1, tier: m.2)
            }
            modeRow("ladder", "おまかせラダー", tier: nil)
            VStack(alignment: .leading, spacing: 6) {
                if store.data.freeNoMissBest > 0 {
                    Text("ノーミス連続クリア 自己ベスト: \(store.data.freeNoMissBest)問")
                        .font(.system(size: 13)).foregroundStyle(Theme.sub)
                }
                Text("デイリーとは別の問題プールから出題します")
                    .font(.system(size: 13)).foregroundStyle(Theme.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            Spacer()
        }
    }

    private func modeRow(_ key: String, _ title: String, tier: Int?) -> some View {
        Button {
            mode = key
            ladderStep = 0
            deal()
        } label: {
            HStack {
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                if let best = store.data.freeBest[key] {
                    Text(String(format: "最速 %.1f秒", best))
                        .font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.sub)
                }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
            .shadow(color: Theme.border.opacity(0.35), radius: 8, y: 3)
        }
        .buttonStyle(PressableButtonStyle(filled: false))
    }

    private var modeTitle: String {
        switch mode {
        case "easy": return "やさしい"
        case "normal": return "ふつう"
        case "hard": return "むずかしい"
        default: return "おまかせラダー"
        }
    }

    private func playArea(mode: String) -> some View {
        GeometryReader { geo in
        VStack(spacing: 0) {
            if mode == "ladder" {
                Text("レベル \(ladderStep + 1) / \(FreeGenerator.ladder.count)")
                    .font(.system(size: 13)).foregroundStyle(Theme.sub).padding(.top, 10)
            }
            Text("1つだけ違う字があります")
                .font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.ink)
                .padding(.top, 14)
            if let puzzle {
                BoardView(puzzle: puzzle, correctStamp: stamp, showMissPenalty: true, maxHeight: geo.size.height - 280) { idx in tap(idx, mode: mode) }
                    .padding(.top, 18)
            }
            Spacer(minLength: 12)
            VStack(spacing: 10) {
                if stamp {
                    Button { deal() } label: {
                        Text("つぎの問題")
                            .font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
                    }
                    .buttonStyle(PressableButtonStyle(filled: true))
                    .opacity(showNext ? 1 : 0)
                }
                Button { self.mode = nil; puzzle = nil } label: {
                    Text("難易度を選び直す")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.sub)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 24)
        }
        }
        }

    private func deal() {
        seed = seed &+ 1
        stamp = false; showNext = false; misses = 0
        if mode == "ladder" {
            puzzle = FreeGenerator.ladderPuzzle(step: ladderStep, exclude: store.data.freeHistory, seed: seed, largeText: settings.largeText)
        } else {
            let tier = mode == "easy" ? 1 : (mode == "normal" ? 2 : 3)
            let cols = mode == "easy" ? 5 : (mode == "normal" ? 6 : 7)
            puzzle = FreeGenerator.next(tier: tier, cols: cols, exclude: store.data.freeHistory, seed: seed, largeText: settings.largeText)
        }
        start = Date()
    }

    private func tap(_ idx: Int, mode: String) {
        guard let puzzle, !stamp else { return }
        if idx == puzzle.oddIndex {
            let sec = Date().timeIntervalSince(start) + Double(misses * 3)
            Feedback.success(settings)
            withAnimation(Motion.stamp) { stamp = true }
            store.recordFree(pairId: puzzle.pair.id, mode: mode, seconds: sec, misses: misses)
            if mode == "ladder" {
                ladderStep = misses >= 3 ? max(0, ladderStep - 1) : min(FreeGenerator.ladder.count - 1, ladderStep + 1)
            }
            Task {
                try? await Task.sleep(nanoseconds: 80_000_000)
                withAnimation(Motion.nextButton) { showNext = true }
            }
        } else {
            misses += 1
        }
    }
}

// MARK: - Time attack (60s, fully separated from records)

struct TimeAttackView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    var onClose: () -> Void = {}
    @State private var phase: Phase = .ready
    @State private var puzzle: Puzzle? = nil
    @State private var stamp = false
    @State private var clears = 0
    @State private var step = 0
    @State private var deadline = Date()
    @State private var seed: UInt64 = UInt64(Date().timeIntervalSince1970)
    enum Phase { case ready, playing, finished }

    var body: some View {
        VStack(spacing: 0) {
                HStack {
                    Text("タイムアタック")
                        .font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.sub)
                    Spacer()
                    Button { onClose() } label: {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.ink)
                    }.buttonStyle(PressableButtonStyle(filled: false))
                }
                .padding(.top, 8)
                switch phase {
                case .ready: readyView
                case .playing: playingView
                case .finished: finishedView
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 68)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    private var readyView: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("60秒で何問解ける？")
                .font(.system(size: 22, weight: .heavy)).foregroundStyle(Theme.ink)
            Text("解くほど難しくなります。記録・カレンダーには残りません")
                .font(.system(size: 14)).foregroundStyle(Theme.sub)
            if store.data.attackBest > 0 {
                Text("自己ベスト: \(store.data.attackBest)問")
                    .font(.system(size: 14).monospacedDigit()).foregroundStyle(Theme.sub)
            }
            Button { startRun() } label: {
                Text("スタート")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
            }
            .buttonStyle(PressableButtonStyle(filled: true))
            .padding(.top, 8)
            Spacer()
        }
    }

    private var playingView: some View {
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.05)) { ctx in
                let remain = max(0, deadline.timeIntervalSince(ctx.date))
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(Theme.border)
                            RoundedRectangle(cornerRadius: 3).fill(Theme.ink)
                                .frame(width: geo.size.width * CGFloat(remain / 60.0))
                        }
                    }
                    .frame(height: 6)
                    HStack {
                        Text(String(format: "残り %.0f秒", ceil(remain)))
                            .font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.sub)
                        Spacer()
                        Text("\(clears)問クリア")
                            .font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.sub)
                    }
                }
                .onChange(of: remain) { _, v in if v <= 0 { finish() } }
            }
            .frame(height: 40)
            .padding(.top, 12)
            if let puzzle {
                BoardView(puzzle: puzzle, correctStamp: stamp,
                          maxHeight: UIScreen.main.bounds.height - 330) { idx in tap(idx) }
                    .padding(.top, 10)
            }
            Spacer()
        }
    }

    private var finishedView: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("終了")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.sub)
            Text("\(clears)問")
                .font(.system(size: 52, weight: .heavy).monospacedDigit()).foregroundStyle(Theme.ink)
            if clears >= store.data.attackBest && clears > 0 {
                Text("自己ベストです").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.vermillion)
            }
            Button { startRun() } label: {
                Text("もう一度")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
            }
            .buttonStyle(PressableButtonStyle(filled: true))
            Button { onClose() } label: {
                Text("ホームへ")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 14).stroke(Theme.ink, lineWidth: 1.5))
            }
            .buttonStyle(PressableButtonStyle(filled: false))
            Spacer()
        }
    }

    private func startRun() {
        clears = 0; step = 0
        deadline = Date().addingTimeInterval(60)
        phase = .playing
        deal()
    }

    private func deal() {
        seed = seed &+ 1
        stamp = false
        puzzle = FreeGenerator.ladderPuzzle(step: step, exclude: store.data.freeHistory, seed: seed, largeText: settings.largeText)
    }

    private func tap(_ idx: Int) {
        guard let puzzle, phase == .playing, !stamp else { return }
        if idx == puzzle.oddIndex {
            Feedback.success(settings)
            withAnimation(Motion.stamp) { stamp = true }
            clears += 1
            step = min(FreeGenerator.ladder.count - 1, step + 1)
            Task {
                try? await Task.sleep(nanoseconds: 150_000_000)
                if phase == .playing { deal() }
            }
        }
    }

    private func finish() {
        guard phase == .playing else { return }
        phase = .finished
        store.recordAttack(clears: clears)
    }
}
