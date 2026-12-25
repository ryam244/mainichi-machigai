import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @State private var monthOffset = 0
    @State private var appearedDays: Set<String> = []
    @State private var didAnimate = false

    private var cal: Calendar { DateUtil.calendar }
    private var today: Date { Date() }

    private func monthDate() -> Date {
        cal.date(byAdding: .month, value: monthOffset, to: today) ?? today
    }

    private func daysGrid() -> [Date?] {
        let month = monthDate()
        let comps = cal.dateComponents([.year, .month], from: month)
        let first = cal.date(from: comps)!
        let range = cal.range(of: .day, in: .month, for: first)!
        // Week starts Sunday: weekday 1=Sun
        let lead = cal.component(.weekday, from: first) - 1
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for d in range {
            cells.append(cal.date(byAdding: .day, value: d - 1, to: first))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    private var yesterdayKey: String {
        DateUtil.key(cal.date(byAdding: .day, value: -1, to: today) ?? today)
    }
    private var dayBeforeKey: String {
        DateUtil.key(cal.date(byAdding: .day, value: -2, to: today) ?? today)
    }
    /// Rescue is offered only for an exact 1-day gap with history before it.
    private var rescueAvailable: Bool {
        !store.data.isPlayed(yesterdayKey)
            && store.data.isPlayed(dayBeforeKey)
            && !(store.record(for: yesterdayKey).rescued)
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("記録").font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.ink)
                    HStack(alignment: .lastTextBaseline, spacing: 16) {
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text("累計").font(.system(size: 15)).foregroundStyle(Theme.sub)
                            Text("\(store.data.totalPlayDays)").font(.system(size: 30, weight: .heavy)).foregroundStyle(Theme.ink)
                            Text("日").font(.system(size: 15)).foregroundStyle(Theme.sub)
                        }
                        Text("れんぞく \(store.data.streak(asOf: today))日")
                            .font(.system(size: 14)).foregroundStyle(Theme.sub)
                    }
                    monthCard
                    if rescueAvailable {
                        rescueCard
                            .transition(.opacity)
                    }
                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 88)
            }
        }
        .navigationBarHidden(true)
        .onAppear { animateMonth() }
    }

    private var monthCard: some View {
        let month = monthDate()
        let f = DateFormatter(); f.calendar = cal; f.timeZone = cal.timeZone; f.dateFormat = "yyyy年M月"
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(f.string(from: month)).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Button { monthOffset -= 1; didAnimate = false; animateMonth() } label: {
                    Image(systemName: "chevron.left").foregroundStyle(Theme.sub)
                }.buttonStyle(.plain)
                Button { monthOffset += 1; didAnimate = false; animateMonth() } label: {
                    Image(systemName: "chevron.right").foregroundStyle(monthOffset >= 0 ? Theme.ringUnused : Theme.sub)
                }.buttonStyle(.plain).disabled(monthOffset >= 0)
            }
            HStack(spacing: 0) {
                ForEach(["日", "月", "火", "水", "木", "金", "土"], id: \.self) { w in
                    Text(w).font(.system(size: 12)).foregroundStyle(Theme.sub)
                        .frame(maxWidth: .infinity)
                }
            }
            let cells = daysGrid()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(0..<cells.count, id: \.self) { i in
                    dayCell(cells[i])
                }
            }
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Circle().fill(Theme.vermillion).frame(width: 10, height: 10)
                    Text("完走").font(.system(size: 12)).foregroundStyle(Theme.sub)
                }
                HStack(spacing: 5) {
                    Circle().stroke(Theme.vermillion, lineWidth: 1.5).frame(width: 10, height: 10)
                    Text("プレイ済み（途中まで）").font(.system(size: 12)).foregroundStyle(Theme.sub)
                }
            }
            .padding(.top, 2)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card))
        .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
        .shadow(color: Theme.border.opacity(0.35), radius: 10, y: 4)
    }

    @ViewBuilder
    private func dayCell(_ date: Date?) -> some View {
        if let date {
            let key = DateUtil.key(date)
            let rec = store.record(for: key)
            let dayNum = cal.component(.day, from: date)
            let isToday = key == DateUtil.todayKey()
            let shown = appearedDays.contains(key) || !didAnimate
            ZStack {
                if rec.completed {
                    Circle().fill(Theme.vermillion)
                    Text("\(dayNum)").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                } else if rec.played || rec.rescued {
                    Circle().stroke(Theme.vermillion, lineWidth: 1.5)
                    Text("\(dayNum)").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink)
                } else if isToday {
                    Circle().stroke(Theme.ink, lineWidth: 1.5)
                    Text("\(dayNum)").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink)
                } else {
                    Text("\(dayNum)").font(.system(size: 14)).foregroundStyle(Theme.ink.opacity(0.75))
                }
            }
            .frame(height: 38)
            .scaleEffect(rec.completed && didAnimate ? (shown ? 1.0 : 0.4) : 1.0)
            .opacity(rec.completed && didAnimate ? (shown ? 1 : 0) : 1)
        } else {
            Color.clear.frame(height: 38)
        }
    }

    private var rescueCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("昨日の分を記録できます")
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    AdService.shared.showRewarded { earned in
                        if earned { store.rescue(key: yesterdayKey) }
                    }
                } label: {
                    Text("記録する").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.vermillion)
                }
                .buttonStyle(.plain)
            }
            Text("広告を見ると、空いた1日分を記録できます")
                .font(.system(size: 12)).foregroundStyle(Theme.sub)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .shadow(color: Theme.border.opacity(0.7), radius: 2, y: 1)
        .shadow(color: Theme.border.opacity(0.35), radius: 8, y: 3)
    }

    /// First-appearance only: stamps press in date order, 14ms apart, <= 0.6s total.
    private func animateMonth() {
        guard !didAnimate else { return }
        didAnimate = true
        let completed = daysGrid().compactMap { $0 }.map { DateUtil.key($0) }
            .filter { store.record(for: $0).completed }
        appearedDays = []
        Task {
            for (i, key) in completed.enumerated() {
                try? await Task.sleep(nanoseconds: 14_000_000)
                withAnimation(Motion.stamp) { appearedDays.insert(key) }
                _ = i
            }
        }
    }
}
