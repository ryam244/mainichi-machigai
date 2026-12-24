import SwiftUI
import UIKit

/// Session data shared with pushed views (reference type: destinations always read current values).
final class SessionModel: ObservableObject {
    @Published var puzzles: [Puzzle] = []
    @Published var results: [QuestionResult] = []
}

struct ContentView: View {
    @State private var tab = 0
    #if DEBUG
    private var showShareCard: Bool { ProcessInfo.processInfo.arguments.contains("-sharecard") }
    #endif
    var body: some View {
        #if DEBUG
        if showShareCard {
            ZStack {
                Theme.paper.ignoresSafeArea()
                if let img = ShareCardView.renderImage(puzzle: ShareCardView.sharePuzzle(),
                                                       totalSeconds: 63.0,
                                                       results: (0..<5).map { QuestionResult(seconds: 8.0 + Double($0) * 2.3, misses: 0, hintUsed: $0 == 2) }) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding(24)
                }
            }
        } else {
            tabBody
        }
        #else
        tabBody
        #endif
    }

    private var tabBody: some View {
        ZStack {
            HomeView()
                .opacity(tab == 0 ? 1 : 0)
                .allowsHitTesting(tab == 0)
            NavigationStack { CalendarView() }
                .opacity(tab == 1 ? 1 : 0)
                .allowsHitTesting(tab == 1)
            NavigationStack { SettingsView() }
                .opacity(tab == 2 ? 1 : 0)
                .allowsHitTesting(tab == 2)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TabBarC(selection: $tab)
        }
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-tab2") { tab = 1 }
            if args.contains("-tab3") { tab = 2 }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @StateObject private var session = SessionModel()
    @State private var path: [Route] = []

    enum Route: Hashable { case play, result, free, attack }

    private var todayKey: String { DateUtil.todayKey() }
    private var today: DayRecord { store.record(for: todayKey) }
    private var resuming: Bool { store.data.inProgressDate == todayKey && !today.completed }
    private var startIndex: Int { resuming ? store.data.inProgressIndex : 0 }
    private var priorResults: [QuestionResult] { resuming ? store.data.inProgressResults : [] }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("毎日間違い探し")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                            .padding(.top, 20)
                        Text("漢字と数字から、違う字を1つ見つける")
                            .font(.system(size: 14)).foregroundStyle(Theme.sub)
                            .padding(.top, 4)

                        todayCard.padding(.top, 28)

                        entryRow(title: "フリープレイ", sub: "難易度を選んで何問でも", route: .free)
                            .padding(.top, 14)
                        entryRow(title: "タイムアタック", sub: store.data.attackBest > 0 ? "60秒 ― 自己ベスト \(store.data.attackBest)問" : "60秒で何問解ける？", route: .attack)
                            .padding(.top, 10)

                        HStack {
                            Spacer()
                            Text("累計 \(store.data.totalPlayDays) 日プレイ")
                                .font(.system(size: 14)).foregroundStyle(Theme.sub)
                            Spacer()
                        }
                        .padding(.top, 28)
                        .padding(.bottom, 20)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                // DEBUG hooks for simulator walkthrough screenshots (導線監査用)
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-autoresult") {
                    session.puzzles = PuzzleFactory.dailySet(for: Date())
                    session.results = (0..<5).map { QuestionResult(seconds: 8.0 + Double($0) * 2.3, misses: $0 % 2, hintUsed: $0 == 2) }
                    path = [.result]
                } else if args.contains("-autostart") {
                    startPlay()
                } else if args.contains("-autofree") {
                    path = [.free]
                } else if args.contains("-autoattack") {
                    path = [.attack]
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .play:
                    PlayView(puzzles: session.puzzles, dateKey: todayKey,
                             startIndex: startIndex, priorResults: priorResults) { results in
                        session.results = results
                        path.append(.result)
                    } onClose: {
                        path = []
                    }
                case .result:
                    ResultView(puzzles: session.puzzles, results: session.results) {
                        path = []
                    }
                case .free:
                    FreePlayView { path = [] }
                case .attack:
                    TimeAttackView { path = [] }
                }
            }
        }
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("今日の5問")
                .font(.system(size: 19, weight: .bold)).foregroundStyle(Theme.ink)
            Text(statusText)
                .font(.system(size: 14)).foregroundStyle(Theme.sub)
                .padding(.top, 6)
            Button { startPlay() } label: {
                Text(buttonTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.ink))
            }
            .buttonStyle(PressableButtonStyle(filled: true))
            .padding(.top, 18)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card))
        .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
        .shadow(color: Theme.border.opacity(0.35), radius: 10, y: 4)
    }

    private func entryRow(title: String, sub: String, route: Route) -> some View {
        Button { path.append(route) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(sub).font(.system(size: 13)).foregroundStyle(Theme.sub)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
            .shadow(color: Theme.border.opacity(0.35), radius: 8, y: 3)
        }
        .buttonStyle(PressableButtonStyle(filled: false))
    }

    private var statusText: String {
        if today.completed, let t = today.totalSeconds {
            return String(format: "今日は完走済み ― %.1f秒でした", t)
        }
        if resuming { return "\(store.data.inProgressIndex)問クリア済み ― 途中から再開できます" }
        return "難易度が少しずつ上がる5問です"
    }

    private var buttonTitle: String {
        if today.completed { return "もう一度（練習）" }
        if resuming { return "つづきからはじめる" }
        return "はじめる"
    }

    private func startPlay() {
        var set = PuzzleFactory.dailySet(for: Date())
        if settings.largeText {
            // Large text: column cap 6 (spec v3 §7); same pairs, re-dealt on a smaller board.
            set = set.map { p in
                guard p.cols > 6 else { return p }
                return PuzzleFactory.puzzle(pair: p.pair, cols: 6, rows: 7, dir: p.displayBase == p.pair.base ? 0 : 1,
                                            seed: UInt64(DateUtil.numericKey(Date()))! * 10 + UInt64(p.pair.id))
            }
        }
        session.puzzles = set
        if !today.completed { store.beginSet(key: todayKey) }
        path.append(.play)
    }
}


// MARK: - Bottom navigation (Plan C: standard bar + vermillion ring on selection)

struct TabBarC: View {
    @Binding var selection: Int
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ringNS

    private let items: [(icon: String, label: String)] = [
        ("house", "ホーム"), ("calendar", "記録"), ("gearshape", "設定")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.border).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { i in
                    Button {
                        if selection != i {
                            selection = i
                            if settings.vibrationOn {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }
                    } label: {
                        VStack(spacing: 3) {
                            ZStack {
                                if selection == i {
                                    Circle()
                                        .stroke(Theme.vermillion, lineWidth: 2)
                                        .frame(width: 42, height: 42)
                                        .matchedGeometryEffect(id: "tabRing", in: ringNS)
                                }
                                Image(systemName: items[i].icon)
                                    .font(.system(size: 21, weight: .medium))
                                    .foregroundStyle(selection == i ? Theme.ink : Theme.sub)
                            }
                            .frame(height: 42)
                            Text(items[i].label)
                                .font(.system(size: 10, weight: selection == i ? .semibold : .regular))
                                .foregroundStyle(selection == i ? Theme.ink : Theme.sub)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 2)
            .animation(reduceMotion ? Motion.fade(true) : Motion.tabRing, value: selection)
        }
        .background(Theme.paper)
    }
}
