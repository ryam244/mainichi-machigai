import SwiftUI
import UIKit
import FirebaseAnalytics

struct CellButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.pressBg : Color.clear)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(reduceMotion ? Motion.fade(true) : Motion.cellPress, value: configuration.isPressed)
    }
}

struct PlayView: View {
    let puzzles: [Puzzle]
    let dateKey: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinish: ([QuestionResult]) -> Void
    var onClose: () -> Void = {}

    @State private var qIndex: Int
    @State private var results: [QuestionResult]
    @State private var phase: Phase = .answering
    @State private var questionStart = Date()
    @State private var misses = 0
    @State private var hintUsed = false
    @State private var hintShown = false
    @State private var setHintUsed = false
    @State private var missFlash: Int? = nil
    @State private var missFlashToken = 0
    @State private var hintNotice: String? = nil
    @State private var hintOrigin: (r: Int, c: Int)? = nil
    @State private var stampOnCell = false
    @State private var showNext = false
    @State private var wrongIndex: Int? = nil
    @State private var wrongDip: CGFloat = 1.0
    @State private var gridOffset: CGFloat = 0
    @State private var gridOpacity: Double = 1.0

    enum Phase { case answering, cleared }

    init(puzzles: [Puzzle], dateKey: String, startIndex: Int, priorResults: [QuestionResult],
         onFinish: @escaping ([QuestionResult]) -> Void,
         onClose: @escaping () -> Void = {}) {
        self.puzzles = puzzles
        self.dateKey = dateKey
        self.onFinish = onFinish
        self.onClose = onClose
        _qIndex = State(initialValue: startIndex)
        _results = State(initialValue: priorResults)
    }

    private var puzzle: Puzzle {
        // Defensive: never subscript out of range even if reached with empty data.
        puzzles.indices.contains(qIndex) ? puzzles[qIndex] : puzzles.first ?? Puzzle(
            pair: PairItem(id: 0, base: "大", odd: "太", script: "kanji", tier: 1, minCellPt: 40, note: "", subtle: false),
            cols: 4, rows: 5, oddIndex: 0, displayBase: "大", displayOdd: "太")
    }

    private var hintBlock: Set<Int> {
        guard hintShown, let o = hintOrigin else { return [] }
        var s = Set<Int>()
        for rr in o.r...min(o.r + 2, puzzle.rows - 1) {
            for cc in o.c...min(o.c + 2, puzzle.cols - 1) {
                s.insert(rr * puzzle.cols + cc)
            }
        }
        return s
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                    header
                    stampsRow.padding(.top, 18)
                    Text("1つだけ違う字があります")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 16)
                    gridCard(boardW: fittedBoardW(geo.size)).padding(.top, 18)
                    Spacer(minLength: 12)
                    bottomArea
                }
            .padding(.horizontal, 20)
            .padding(.bottom, 68)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper.ignoresSafeArea())
        }
        .navigationBarHidden(true)
        .onAppear {
            questionStart = Date()
            Analytics.logEvent("puzzle_start", parameters: ["tier": puzzle.pair.tier, "mode": "daily"])
        }
        .onChange(of: qIndex) { _, _ in
            Analytics.logEvent("puzzle_start", parameters: ["tier": puzzle.pair.tier, "mode": "daily"])
        }
    }

    /// Board width fitted to BOTH the screen width and the visible height, so the
    /// bottom button (hint / next) can never be pushed under the tab bar on tall
    /// boards (e.g. 6 cols x 8 rows). Measured chrome above/below the board is
    /// ~307pt on a 759pt layout (budget 320 leaves slack for the spacer).
    private func fittedBoardW(_ size: CGSize) -> CGFloat {
        let widthW = min(size.width - 40, 430)
        let heightCell = max(30, (size.height - 320)) / CGFloat(puzzle.rows)
        let cell = min(widthW / CGFloat(puzzle.cols), heightCell)
        return cell * CGFloat(puzzle.cols)
    }

    private var header: some View {
        HStack {
            Text("第\(qIndex + 1)問")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.sub)
            Spacer()
            Button { onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.ink)
            }
            .buttonStyle(PressableButtonStyle(filled: false))
        }
        .padding(.top, 8)
    }

    private var stampsRow: some View {
        HStack(spacing: 14) {
            ForEach(0..<puzzles.count, id: \.self) { i in
                StampView(kind: stampKind(i))
            }
        }
    }

    private func stampKind(_ i: Int) -> StampView.Kind {
        if i < results.count { return results[i].hintUsed ? .clearedWithHint : .cleared }
        if i == qIndex && phase == .cleared { return (hintUsed ? StampView.Kind.clearedWithHint : .cleared) }
        if i == qIndex { return .current }
        return .upcoming
    }

    private func gridCard(boardW: CGFloat) -> some View {
        let cell = boardW / CGFloat(puzzle.cols)
        return ZStack {
            RoundedRectangle(cornerRadius: 18).fill(Theme.card)
                .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
                .shadow(color: Theme.border.opacity(0.35), radius: 10, y: 4)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: puzzle.cols), spacing: 0) {
                ForEach(0..<puzzle.cellCount, id: \.self) { idx in
                    cellView(idx, cell: cell)
                }
            }
            .frame(width: boardW, height: cell * CGFloat(puzzle.rows))
            if hintShown { hintFrameOverlay(cell: cell, boardW: boardW) }
        }
        .frame(width: boardW, height: cell * CGFloat(puzzle.rows))
        .frame(maxWidth: .infinity)
        .offset(x: gridOffset)
        .opacity(gridOpacity)
    }

    private func cellView(_ idx: Int, cell: CGFloat) -> some View {
        let isOdd = idx == puzzle.oddIndex
        return Button {
            tapCell(idx)
        } label: {
            ZStack {
                Rectangle().fill(hintBlock.contains(idx) ? Theme.pressBg : Color.clear)
                    .animation(Motion.fade(reduceMotion), value: hintShown)
                Text(isOdd ? puzzle.displayOdd : puzzle.displayBase)
                    .font(.system(size: cell * 0.58, weight: .medium))
                    .foregroundStyle(Theme.ink)
                if stampOnCell && isOdd {
                    ZStack {
                        Circle().stroke(Theme.vermillion, lineWidth: 2.5)
                        Circle().stroke(Theme.vermillion, lineWidth: 2.5).padding(5)
                    }
                    .padding(3)
                    .transition(.scale.combined(with: .opacity))
                }
                if missFlash == idx {
                    Text("+3秒")
                        .font(.system(size: max(11, cell * 0.26), weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.pressBg))
                        .offset(y: -cell * 0.34)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(width: cell, height: cell)
            .scaleEffect(idx == wrongIndex ? wrongDip : 1.0)
            .contentShape(Rectangle())
        }
        .buttonStyle(CellButtonStyle())
        .disabled(phase == .cleared)
    }

    private func hintFrameOverlay(cell: CGFloat, boardW: CGFloat) -> some View {
        let o = hintOrigin ?? (r: 0, c: 0)
        let r1 = min(o.r + 2, puzzle.rows - 1), c1 = min(o.c + 2, puzzle.cols - 1)
        let w = CGFloat(c1 - o.c + 1) * cell, h = CGFloat(r1 - o.r + 1) * cell
        return RoundedRectangle(cornerRadius: 8)
            .stroke(Theme.ink, lineWidth: 1.5)
            .frame(width: w, height: h)
            .position(x: CGFloat(o.c) * cell + w / 2, y: CGFloat(o.r) * cell + h / 2)
            .transition(.opacity)
    }

    private var bottomArea: some View {
        VStack(spacing: 10) {
            if phase == .cleared {
                Button {
                    advance()
                } label: {
                    Text(qIndex + 1 == puzzles.count ? "結果を見る" : "つぎの問題")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
                }
                .buttonStyle(PressableButtonStyle(filled: true))
                .opacity(showNext ? 1 : 0)
                .offset(y: showNext || reduceMotion ? 0 : 8)
            } else {
                Button {
                    AdService.shared.showRewarded { earned in
                        if earned { useHint() } else { showHintNotice() }
                    }
                } label: {
                    Text("ヒント ― 範囲をしぼる")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(hintUsed || setHintUsed ? Theme.ringUnused : Theme.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(RoundedRectangle(cornerRadius: 14).stroke(hintUsed || setHintUsed ? Theme.border : Theme.ink, lineWidth: 1.5))
                }
                .buttonStyle(PressableButtonStyle(filled: false))
                .disabled(hintUsed || setHintUsed)
                Text(hintNotice ?? (setHintUsed && !hintUsed ? "ヒントは1セットに1回までです" : "広告を見ると使えます（1セット1回）"))
                    .font(.system(size: 13)).foregroundStyle(hintNotice != nil ? Theme.vermillion : Theme.sub)
            }
        }
        .padding(.bottom, 24)
    }

    // MARK: - Actions

    private func tapCell(_ idx: Int) {
        guard phase == .answering else { return }
        if idx == puzzle.oddIndex {
            let sec = Date().timeIntervalSince(questionStart) + Double(misses * 3)
            let result = QuestionResult(seconds: sec, misses: misses, hintUsed: hintUsed)
            phase = .cleared
            Feedback.success(settings)
            withAnimation(reduceMotion ? Motion.fade(true) : Motion.stamp) { stampOnCell = true }
            Analytics.logEvent("puzzle_clear", parameters: ["tier": puzzle.pair.tier, "mode": "daily", "hint": hintUsed ? 1 : 0])
            ReviewPrompter.noteDailyClear()
            let isFirstClearEver = store.data.days.values.allSatisfy { !$0.played && !$0.rescued }
            store.markCleared(key: dateKey, result: result, index: qIndex)
            if isFirstClearEver {
                NotificationManager.requestAfterFirstClear(settings: settings, store: store)
            } else {
                NotificationManager.schedule(settings: settings, store: store)
            }
            results = store.data.inProgressResults.isEmpty && store.data.inProgressDate != dateKey
                ? results + [result] : storeResultsFallback(result)
            Task {
                try? await Task.sleep(nanoseconds: 80_000_000)
                withAnimation(reduceMotion ? Motion.fade(true) : Motion.nextButton) { showNext = true }
            }
        } else {
            misses += 1
            Feedback.soft(settings)
            missFlash = idx
            missFlashToken += 1
            let token = missFlashToken
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                if missFlashToken == token { missFlash = nil }
            }
            wrongIndex = idx
            if !reduceMotion {
                withAnimation(Motion.wrongDip) { wrongDip = 0.96 }
                Task {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    withAnimation(Motion.wrongDip) { wrongDip = 1.0 }
                    wrongIndex = nil
                }
            }
        }
    }

    private func storeResultsFallback(_ latest: QuestionResult) -> [QuestionResult] {
        // markCleared persists into the store; mirror it for the result screen.
        if store.data.inProgressDate == dateKey, !store.data.inProgressResults.isEmpty {
            return store.data.inProgressResults
        }
        return results + [latest]
    }

    private func showHintNotice() {
        hintNotice = "広告が表示できず、ヒントを使えませんでした"
        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            hintNotice = nil
        }
    }

    private func useHint() {
        guard !hintUsed else { return }
        hintUsed = true
        setHintUsed = true
        let r = puzzle.oddIndex / puzzle.cols, c = puzzle.oddIndex % puzzle.cols
        let rLo = max(0, r - 2), rHi = min(r, max(0, puzzle.rows - 3))
        let cLo = max(0, c - 2), cHi = min(c, max(0, puzzle.cols - 3))
        hintOrigin = (r: Int.random(in: rLo...max(rLo, rHi)), c: Int.random(in: cLo...max(cLo, cHi)))
        Feedback.selection(settings)
        withAnimation(reduceMotion ? Motion.fade(true) : Motion.hintFrame) { hintShown = true }
    }

    private func advance() {
        if qIndex + 1 == puzzles.count {
            let total = results.reduce(0) { $0 + $1.seconds }
            store.completeSet(key: dateKey, totalSeconds: total)
            onFinish(results)
            return
        }
        Task {
            if !reduceMotion {
                withAnimation(.easeIn(duration: 0.13)) { gridOffset = -16; gridOpacity = 0 }
                try? await Task.sleep(nanoseconds: 130_000_000)
            }
            qIndex += 1
            phase = .answering
            misses = 0; hintUsed = false; hintShown = false; hintOrigin = nil; missFlash = nil
            stampOnCell = false; showNext = false
            questionStart = Date()
            gridOffset = reduceMotion ? 0 : 16
            gridOpacity = reduceMotion ? 1 : 0
            withAnimation(reduceMotion ? Motion.fade(true) : Motion.gridIn) { gridOffset = 0; gridOpacity = 1 }
        }
    }
}
