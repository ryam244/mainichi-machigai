import SwiftUI

/// Shared puzzle board (used by free play and time attack; daily PlayView has its own
/// instance-tuned board with identical visuals and motion values).
struct BoardView: View {
    let puzzle: Puzzle
    var correctStamp: Bool = false
    var showMissPenalty: Bool = false
    var maxHeight: CGFloat? = nil
    var onTap: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wrongIndex: Int? = nil
    @State private var wrongDip: CGFloat = 1.0
    @State private var penaltyIndex: Int? = nil
    @State private var penaltyToken = 0
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        let widthW = min(UIScreen.main.bounds.width - 40, 430)
        let cell = min(widthW / CGFloat(puzzle.cols),
                       (maxHeight ?? .greatestFiniteMagnitude) / CGFloat(puzzle.rows))
        let boardW = cell * CGFloat(puzzle.cols)
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(Theme.card)
                .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
                .shadow(color: Theme.border.opacity(0.35), radius: 10, y: 4)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: puzzle.cols), spacing: 0) {
                ForEach(0..<puzzle.cellCount, id: \.self) { idx in
                    cellView(idx, cell: cell)
                }
            }
            .frame(width: boardW, height: cell * CGFloat(puzzle.rows))
        }
        .frame(width: boardW, height: cell * CGFloat(puzzle.rows))
        .frame(maxWidth: .infinity)
    }

    private func cellView(_ idx: Int, cell: CGFloat) -> some View {
        let isOdd = idx == puzzle.oddIndex
        return Button {
            if !isOdd { dip(idx) }
            onTap(idx)
        } label: {
            ZStack {
                Text(isOdd ? puzzle.displayOdd : puzzle.displayBase)
                    .font(.system(size: cell * 0.58, weight: .medium))
                    .foregroundStyle(Theme.ink)
                if correctStamp && isOdd {
                    ZStack {
                        Circle().stroke(Theme.vermillion, lineWidth: 2.5)
                        Circle().stroke(Theme.vermillion, lineWidth: 2.5).padding(5)
                    }
                    .padding(3)
                    .transition(.scale.combined(with: .opacity))
                }
                if showMissPenalty && penaltyIndex == idx {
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
    }

    private func dip(_ idx: Int) {
        Feedback.soft(settings)
        if showMissPenalty {
            penaltyIndex = idx
            penaltyToken += 1
            let token = penaltyToken
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                if penaltyToken == token { penaltyIndex = nil }
            }
        }
        guard !reduceMotion else { return }
        wrongIndex = idx
        withAnimation(Motion.wrongDip) { wrongDip = 0.96 }
        Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            withAnimation(Motion.wrongDip) { wrongDip = 1.0 }
            wrongIndex = nil
        }
    }
}

/// Free-play puzzle generator: separate pool from the daily schedule,
/// excludes the last 20 served pairs, applies the large-text column cap.
enum FreeGenerator {
    static let ladder: [(tier: Int, cols: Int)] = [(1,4),(1,5),(2,5),(2,6),(2,7),(3,6),(3,7),(3,8)]

    static func next(tier: Int, cols: Int, exclude: [Int], seed: UInt64, largeText: Bool) -> Puzzle {
        var rng = SplitMix64(seed: seed)
        let cappedCols = largeText ? min(cols, 6) : cols
        var pool = DataStore.pools[tier]!.filter { !exclude.suffix(20).contains($0.id) && Double($0.minCellPt) <= 358.0 / Double(cappedCols) }
        if pool.isEmpty { pool = DataStore.pools[tier]! }
        let pair = pool[rng.below(pool.count)]
        let rows = cappedCols + rng.below(3)
        return PuzzleFactory.puzzle(pair: pair, cols: cappedCols, rows: rows, dir: rng.below(2),
                                    seed: seed &+ 7)
    }

    static func ladderPuzzle(step: Int, exclude: [Int], seed: UInt64, largeText: Bool) -> Puzzle {
        let s = ladder[min(max(step, 0), ladder.count - 1)]
        return next(tier: s.tier, cols: s.cols, exclude: exclude, seed: seed, largeText: largeText)
    }
}
