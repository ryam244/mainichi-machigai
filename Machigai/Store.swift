import Foundation

struct QuestionResult: Codable {
    var seconds: Double
    var misses: Int
    var hintUsed: Bool
}

struct DayRecord: Codable {
    var played: Bool = false        // >= 1 question cleared (プレイ済み)
    var completed: Bool = false     // full 5-question set finished (完走)
    var totalSeconds: Double? = nil // set only on completion
    var rescued: Bool = false       // streak rescue applied to this date
}

struct SaveData: Codable {
    var days: [String: DayRecord] = [:]
    var inProgressDate: String? = nil
    var inProgressIndex: Int = 0
    var inProgressResults: [QuestionResult] = []
    // Free play / time attack
    var freeHistory: [Int] = []              // recent pair ids (newest last), for re-serve exclusion
    var freeBest: [String: Double] = [:]     // fastest single-question seconds per mode
    var freeNoMissCurrent: Int = 0
    var freeNoMissBest: Int = 0
    var attackBest: Int = 0                  // most clears in one 60s run
    var totalPlayDays: Int {
        days.values.filter { $0.played || $0.rescued }.count
    }
    /// Current streak: consecutive played/rescued days ending today (or yesterday if today not yet played).
    func streak(asOf today: Date) -> Int {
        let cal = DateUtil.calendar
        var count = 0
        var day = today
        if !isPlayed(DateUtil.key(day)) {
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while isPlayed(DateUtil.key(day)) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }
    func isPlayed(_ key: String) -> Bool {
        guard let r = days[key] else { return false }
        return r.played || r.rescued
    }
}

final class Store: ObservableObject {
    @Published var data: SaveData
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("machigai-save.json")
        if let raw = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(SaveData.self, from: raw) {
            data = decoded
        } else {
            data = SaveData()
        }
    }

    func save() {
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: url, options: [.atomic])
        }
    }

    func record(for key: String) -> DayRecord { data.days[key] ?? DayRecord() }

    func markCleared(key: String, result: QuestionResult, index: Int) {
        var rec = record(for: key)
        rec.played = true
        data.days[key] = rec
        if data.inProgressDate == key {
            if data.inProgressResults.count == index {
                data.inProgressResults.append(result)
            } else if data.inProgressResults.count > index {
                data.inProgressResults[index] = result
            }
            data.inProgressIndex = index + 1
        }
        save()
    }

    func beginSet(key: String) {
        if data.inProgressDate != key {
            data.inProgressDate = key
            data.inProgressIndex = 0
            data.inProgressResults = []
            save()
        }
    }

    /// Streak rescue: mark a missed day as recorded (played via rescue, not completed).
    func rescue(key: String) {
        var rec = record(for: key)
        rec.rescued = true
        rec.played = true
        data.days[key] = rec
        save()
    }

    func recordFree(pairId: Int, mode: String, seconds: Double, misses: Int) {
        data.freeHistory.append(pairId)
        if data.freeHistory.count > 40 { data.freeHistory.removeFirst(data.freeHistory.count - 40) }
        if let best = data.freeBest[mode] {
            if seconds < best { data.freeBest[mode] = seconds }
        } else {
            data.freeBest[mode] = seconds
        }
        if misses == 0 {
            data.freeNoMissCurrent += 1
            data.freeNoMissBest = max(data.freeNoMissBest, data.freeNoMissCurrent)
        } else {
            data.freeNoMissCurrent = 0
        }
        save()
    }

    func recordAttack(clears: Int) {
        if clears > data.attackBest { data.attackBest = clears; save() }
    }

    func completeSet(key: String, totalSeconds: Double) {
        var rec = record(for: key)
        rec.played = true
        rec.completed = true
        if rec.totalSeconds == nil { rec.totalSeconds = totalSeconds }
        data.days[key] = rec
        if data.inProgressDate == key {
            data.inProgressDate = nil
            data.inProgressIndex = 0
            data.inProgressResults = []
        }
        save()
    }
}
