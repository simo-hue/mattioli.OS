// Run with tool/test_watch.sh. No simulator, account, or network required.
import Foundation

@main
struct JournalTests {
    static func main() throws {
        let calendar = Day.calendar
        let date = calendar.date(from: DateComponents(year: 2025, month: 12, day: 31))!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: date)!
        let key = Day.key(date)
        precondition(Period.allCases.map { $0.key(date) } == ["2025-12-29", "2025-12", "2025-Q4", "2025", ""])
        precondition(Day.weekday(tomorrow) == 4)

        let habit = Habit(id: "a", title: "Test", color: 321, weekdays: [], start: key, end: nil,
                          status: "", amount: 0, target: 5, step: 1, unit: "", limit: false,
                          automatic: false, manual: false, unknown: false)
        let base = Snapshot(day: key, habits: [habit], goals: [], categories: [], slots: 1)
        let goal = Goal(id: "g", title: "Book", period: .weekly, key: "2025-12-29",
                        category: nil, status: "active")
        var state = Journal()
        state.receive(Envelope(scope: "one", snapshot: base))
        state.append(Edit(day: key, kind: "amount", id: "a", amount: 5))
        state.append(Edit(day: key, kind: "check", check: CheckIn(mood: 8, energy: 7)))
        state.append(Edit(day: key, kind: "create", goal: goal))
        state.append(Edit(day: key, kind: "goal", id: "g", status: "completed"))
        state = try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(state))
        let view = base.project(date, pending: state.pending)
        precondition(view.summary.done == 1 && view.check?.energy == 7)
        precondition(view.goals.count == 1 && view.slots == 0 && view.goals.first?.status == "completed")
        let rollover = base.project(tomorrow, pending: state.pending)
        precondition(rollover.summary.done == 0 && rollover.check == nil && rollover.goals.count == 1)
        state.receive(Envelope(scope: "one", client: "other", ack: 4, snapshot: base))
        precondition(state.pending.count == 4)
        state.receive(Envelope(scope: "one", client: state.client, ack: 3, rejected: 2, snapshot: view))
        precondition(state.pending.map(\.seq) == [4] && state.warning)
        for _ in 1...40 { state.append(Edit(kind: "habit", id: "a", status: "done")) }
        let batch = try JSONSerialization.jsonObject(with: Data(state.outbox().utf8)) as! [String: Any]
        precondition((batch["edits"] as! [Any]).count == 32)
        state.receive(Envelope(scope: ""))
        precondition(state.pending.isEmpty && state.base.snapshot == nil && !state.warning)
        print("Watch journal, periods, relaunch, rollover, batching and revocation passed.")
    }
}
