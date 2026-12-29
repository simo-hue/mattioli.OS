import Foundation

struct Habit: Codable, Identifiable {
    let id, title: String
    let color: Int
    let weekdays: [Int]
    let start, end: String?
    var status: String
    var amount: Double
    let target, step: Double?
    let unit: String?
    let limit, automatic: Bool
    var manual, unknown: Bool
    var fraction: Double?
    var done: Bool { status == "done" }
    func scheduled(_ date: Date) -> Bool {
        let day = Day.key(date)
        return (start ?? "") <= day && (end ?? "9999") >= day &&
            (weekdays.isEmpty || weekdays.contains(Day.weekday(date)))
    }
}

struct Category: Codable, Identifiable {
    let id, title: String
    let color: Int
}

enum Period: String, CaseIterable, Codable {
    case weekly, monthly, quarterly, annual, lifetime
    var title: String {
        switch self {
        case .weekly: return L.weekly
        case .monthly: return L.monthly
        case .quarterly: return L.quarterly
        case .annual: return L.annual
        case .lifetime: return L.lifetime
        }
    }

    var shortTitle: String {
        switch self {
        case .weekly: return L.week
        case .monthly: return L.month
        case .quarterly: return L.quarter
        case .annual: return L.year
        case .lifetime: return L.life
        }
    }

    // Stored weekly goals use the Monday of a Monday–Sunday week.
    func key(_ date: Date) -> String {
        let day = Day.key(date)
        switch self {
        case .weekly:
            return Day.key(Day.calendar.date(byAdding: .day, value: 1 - Day.weekday(date), to: date)!)
        case .monthly: return String(day.prefix(7))
        case .quarterly: return "\(day.prefix(4))-Q\((Day.calendar.component(.month, from: date) + 2) / 3)"
        case .annual: return String(day.prefix(4))
        case .lifetime: return ""
        }
    }
}

struct Goal: Codable, Identifiable {
    let id, title: String
    let period: Period
    let key: String
    let category: String?
    var status: String
}

struct CheckIn: Codable, Equatable {
    var mood, energy: Int
}

struct Edit: Codable {
    var seq = 0
    var day = Day.key()
    let kind: String
    var id = ""
    var status: String?
    var amount: Double?
    var check: CheckIn?
    var goal: Goal?
}

struct Snapshot: Codable {
    var day: String
    var habits: [Habit]
    var goals: [Goal]
    var categories: [Category]
    var check: CheckIn?
    var slots: Int?

    var summary: Summary {
        Summary(day: day, done: habits.filter(\.done).count, total: habits.count)
    }

    func project(_ date: Date, pending: [Edit]) -> Snapshot {
        var result = self
        result.day = Day.key(date)
        result.habits = habits.filter { $0.scheduled(date) }
        if day != result.day {
            result.check = nil
            for i in result.habits.indices {
                result.habits[i].status = ""
                result.habits[i].amount = 0
                result.habits[i].fraction = nil
                result.habits[i].manual = false
                result.habits[i].unknown = false
            }
        }
        for edit in pending {
            switch edit.kind {
            case "create":
                if let goal = edit.goal, !result.goals.contains(where: { $0.id == goal.id }) {
                    result.goals.append(goal)
                    if let slots = result.slots { result.slots = max(slots - 1, 0) }
                }
            case "goal":
                if let i = result.goals.firstIndex(where: { $0.id == edit.id }) {
                    result.goals[i].status = edit.status ?? "active"
                }
            case "check":
                if edit.day == result.day { result.check = edit.check }
            default:
                guard edit.day == result.day,
                      let i = result.habits.firstIndex(where: { $0.id == edit.id }) else { continue }
                var habit = result.habits[i]
                if let amount = edit.amount, let target = habit.target {
                    habit.amount = amount
                    habit.status = habit.limit ? (amount > target ? "missed" : "") : (amount >= target ? "done" : "")
                } else {
                    habit.status = edit.status ?? ""
                    habit.manual = habit.automatic && !habit.status.isEmpty
                    habit.unknown = false
                }
                result.habits[i] = habit
            }
        }
        return result
    }
}

struct Envelope: Codable {
    let scope: String
    var client: String?
    var ack: Int?
    var rejected: Int?
    var snapshot: Snapshot?
}

struct Journal: Codable {
    var client = UUID().uuidString
    var base = Envelope(scope: "")
    var revision: Double?
    var sequence = 0
    var pending: [Edit] = []
    var warning = false

    mutating func receive(_ envelope: Envelope) {
        if envelope.scope != base.scope { self = Journal() }
        if client == envelope.client, let ack = envelope.ack {
            if let rejected = envelope.rejected, pending.contains(where: { $0.seq == rejected }) {
                warning = true
            }
            pending.removeAll { $0.seq <= ack }
            sequence = max(sequence, ack)
        }
        base = envelope
    }

    mutating func append(_ edit: Edit) {
        sequence += 1
        var item = edit
        item.seq = sequence
        pending.append(item)
    }

    struct Batch: Encodable {
        let scope, client: String
        let edits: [Edit]
    }

    func outbox() throws -> String {
        let batch = Batch(scope: base.scope, client: client, edits: Array(pending.prefix(32)))
        // An identical queue must produce identical bytes, otherwise every
        // foreground refresh wakes the phone for a redundant context.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(batch), as: UTF8.self)
    }
}
