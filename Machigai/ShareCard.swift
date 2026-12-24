import SwiftUI

/// Participatory share card (1080x1080): a past/share-only puzzle, never today's daily.
/// Shows the player's total time and stamps; miss count is never shown.
struct ShareCardView: View {
    let puzzle: Puzzle
    let totalSeconds: Double
    let results: [QuestionResult]

    var body: some View {
        ZStack {
            Theme.paper
            VStack(spacing: 0) {
                Text("あなたは何秒で見つけられる？")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 56)
                grid.padding(.top, 36)
                HStack(spacing: 16) {
                    ForEach(0..<results.count, id: \.self) { i in
                        StampView(kind: results[i].hintUsed ? .clearedWithHint : .cleared, size: 54)
                    }
                }
                .padding(.top, 36)
                Text(String(format: "わたしは %.1f秒でした", totalSeconds))
                    .font(.system(size: 34, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 20)
                Spacer()
                Text("毎日間違い探し ― App Storeで検索")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(Theme.sub)
                    .padding(.bottom, 44)
            }
            .frame(width: 1080, height: 1080)
        }
        .frame(width: 1080, height: 1080)
    }

    private var grid: some View {
        let side: CGFloat = 760
        let cell = side / CGFloat(puzzle.cols)
        return ZStack {
            RoundedRectangle(cornerRadius: 36).fill(Theme.card)
                .shadow(color: Theme.border.opacity(0.7), radius: 4, y: 2)
                .shadow(color: Theme.border.opacity(0.35), radius: 20, y: 8)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: puzzle.cols), spacing: 0) {
                ForEach(0..<puzzle.cellCount, id: \.self) { idx in
                    Text(idx == puzzle.oddIndex ? puzzle.displayOdd : puzzle.displayBase)
                        .font(.system(size: cell * 0.58, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .frame(width: cell, height: cell)
                }
            }
            .frame(width: side, height: cell * CGFloat(puzzle.rows))
        }
        .frame(width: side, height: cell * CGFloat(puzzle.rows))
    }

    /// Share-only puzzle: yesterday's daily Q1 if available, else a fixed-seed free puzzle.
    static func sharePuzzle() -> Puzzle {
        let cal = DateUtil.calendar
        if let yesterday = cal.date(byAdding: .day, value: -1, to: Date()) {
            let set = PuzzleFactory.dailySet(for: yesterday)
            if let first = set.first { return first }
        }
        return FreeGenerator.next(tier: 2, cols: 6, exclude: [], seed: 20261224, largeText: false)
    }

    @MainActor
    static func renderImage(puzzle: Puzzle, totalSeconds: Double, results: [QuestionResult]) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(puzzle: puzzle, totalSeconds: totalSeconds, results: results))
        renderer.scale = 1.0
        return renderer.uiImage
    }
}
