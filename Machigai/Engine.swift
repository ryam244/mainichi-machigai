import Foundation

// MARK: - SplitMix64 (deterministic PRNG; mirrors pairs/make_schedule.py)

struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

// MARK: - Pair DB

struct PairItem: Codable, Identifiable {
    let id: Int
    let base: String
    let odd: String
    let script: String
    let tier: Int
    let minCellPt: Int
    let note: String
}

// MARK: - Daily schedule (pre-generated, machine-checked)

struct ScheduleQuestion: Codable {
    let pairId: Int
    let tier: Int
    let cols: Int
    let rows: Int
    let dir: Int
}

struct ScheduleDay: Codable {
    let date: String
    let weekday: Int
    let questions: [ScheduleQuestion]
}

// MARK: - Puzzle

struct Puzzle {
    let pair: PairItem
    let cols: Int
    let rows: Int
    let oddIndex: Int
    let displayBase: String   // glyph filling the board
    let displayOdd: String    // the one different glyph
    var cellCount: Int { cols * rows }
}

enum PuzzleFactory {
    static func puzzle(pair: PairItem, cols: Int, rows: Int, dir: Int, seed: UInt64) -> Puzzle {
        var rng = SplitMix64(seed: seed)
        let idx = rng.below(cols * rows)
        return Puzzle(pair: pair, cols: cols, rows: rows, oddIndex: idx,
                      displayBase: dir == 0 ? pair.base : pair.odd,
                      displayOdd: dir == 0 ? pair.odd : pair.base)
    }

    /// Daily set for a JST date: pre-generated schedule first, deterministic fallback otherwise.
    static func dailySet(for date: Date) -> [Puzzle] {
        let key = DateUtil.key(date)
        if let day = DataStore.scheduleByDate[key] {
            return day.questions.enumerated().map { (i, q) in
                let pair = DataStore.pairById[q.pairId]!
                return puzzle(pair: pair, cols: q.cols, rows: q.rows, dir: q.dir,
                              seed: UInt64(DateUtil.numericKey(date))! * 10 + UInt64(i))
            }
        }
        // Fallback: same weekday patterns as the generator, no cross-day interval memory.
        let wd = DateUtil.weekdayMon0(date)
        let tiers = DataStore.tierPattern[wd]
        let colsP = DataStore.colsPattern[wd]
        var rng = SplitMix64(seed: UInt64(DateUtil.numericKey(date))!)
        return (0..<5).map { i in
            let pool = DataStore.pools[tiers[i]]!
            let pair = pool[rng.below(pool.count)]
            let cols = colsP[i]
            let rows = cols + rng.below(3)
            return puzzle(pair: pair, cols: cols, rows: rows, dir: rng.below(2),
                          seed: UInt64(DateUtil.numericKey(date))! * 10 + UInt64(i))
        }
    }
}

// MARK: - Data store (bundled JSON)

enum DataStore {
    static let pairs: [PairItem] = load("pairs")
    static let pairById: [Int: PairItem] = Dictionary(uniqueKeysWithValues: pairs.map { ($0.id, $0) })
    static let pools: [Int: [PairItem]] = Dictionary(grouping: pairs, by: \.tier)
    static let scheduleByDate: [String: ScheduleDay] = {
        let days: [ScheduleDay] = load("daily_schedule")
        return Dictionary(uniqueKeysWithValues: days.map { ($0.date, $0) })
    }()
    // Sun Q1 = T2 warm-up (Ariyama, 2026-12-24)
    static let tierPattern = [[1,1,1,2,2],[1,1,2,2,2],[1,2,2,2,3],[2,2,2,3,3],[2,2,3,3,3],[2,3,3,3,3],[2,3,3,3,3]]
    static let colsPattern = [[4,4,5,5,5],[4,5,5,5,6],[5,5,6,6,6],[5,6,6,6,7],[6,6,7,7,7],[6,7,7,8,8],[6,7,8,8,8]]

    static func load<T: Decodable>(_ name: String) -> T {
        let url = Bundle.main.url(forResource: name, withExtension: "json")!
        let data = try! Data(contentsOf: url)
        return try! JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - Dates (Asia/Tokyo fixed)

enum DateUtil {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }
    static func key(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    static func numericKey(_ date: Date) -> String { key(date).replacingOccurrences(of: "-", with: "") }
    static func weekdayMon0(_ date: Date) -> Int {
        // Calendar weekday: 1=Sun..7=Sat -> Mon=0..Sun=6
        let w = calendar.component(.weekday, from: date)
        return (w + 5) % 7
    }
    static func todayKey() -> String { key(Date()) }
}
