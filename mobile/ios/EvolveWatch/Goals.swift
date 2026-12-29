import SwiftUI

struct Goals: View {
    @EnvironmentObject var store: WatchStore
    let data: Snapshot
    @State private var selected: Goal?
    @State private var creating = false
    @State private var expanded = false
    @State private var period = Period.weekly
    @State private var choosingPeriod = false

    var body: some View {
        let key = period.key(store.now)
        let current = data.goals.filter { $0.period == period && $0.key == key }
        let active = current.filter { $0.status == "active" }
        let closed = current.filter { $0.status != "active" }
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 3) {
                    Text(L.goals).font(.system(.title3, design: .rounded).bold())
                        .lineLimit(1).minimumScaleFactor(0.5).allowsTightening(true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    periodSelector
                    if data.slots != 0 {
                        Button { creating = true } label: {
                            Label(L.newGoal, systemImage: "plus").labelStyle(.iconOnly)
                        }
                        .buttonBorderShape(.circle)
                        .frame(width: 44)
                        .tint(.ice)
                    }
                }.padding(.horizontal, 3)
                if data.slots == 0 {
                    Text(L.limit).font(.footnote).foregroundStyle(.secondary)
                }
                if active.isEmpty {
                    Text(L.noGoals).font(.footnote).foregroundStyle(.secondary).padding(6)
                }
                ForEach(active) { row($0) }
                if !closed.isEmpty {
                    Button { expanded.toggle() } label: {
                        Label(L.closed + " · \(closed.count)", systemImage: expanded ? "chevron.up" : "chevron.down")
                            .font(.footnote)
                    }
                    if expanded { ForEach(closed) { row($0) } }
                }
            }
            .padding(.bottom, 24)
            .privacySensitive()
        }
        .sheet(isPresented: $creating) { CreateGoal(categories: data.categories, period: period) }
        .confirmationDialog(selected?.title ?? "", isPresented: Binding(
            get: { selected != nil }, set: { if !$0 { selected = nil } }),
            titleVisibility: .visible, presenting: selected) { goal in
            if goal.status != "completed" { Button(L.completed) { change(goal, "completed") } }
            if goal.status != "active" { Button(L.reopen) { change(goal, "active") } }
            if goal.status != "failed" { Button(L.failed, role: .destructive) { change(goal, "failed") } }
        }
    }

    private var periodSelector: some View {
        Button { choosingPeriod = true } label: {
            HStack(spacing: 2) {
                Text(period.shortTitle).font(.footnote.weight(.medium))
                    .fontWidth(.condensed)
                    .lineLimit(1).minimumScaleFactor(0.6).allowsTightening(true)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .padding(.horizontal, 4)
            .frame(minWidth: 58, maxWidth: .infinity, minHeight: 34)
            .foregroundStyle(Color.ice)
            .background(Color.ice.opacity(0.22), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(period.title)
        .accessibilityIdentifier("goals.period")
        .confirmationDialog(L.period, isPresented: $choosingPeriod, titleVisibility: .visible) {
            ForEach(Period.allCases, id: \.self) { option in
                Button(option.title) {
                    if period != option {
                        period = option
                        expanded = false
                    }
                }
            }
        }
    }

    private func change(_ goal: Goal, _ status: String) {
        store.submit(Edit(kind: "goal", id: goal.id, status: status), success: status == "completed")
    }

    private func row(_ goal: Goal) -> some View {
        let category = data.categories.first { $0.id == goal.category }
        let tint = category.map { Color.habit($0.color) } ?? .iris
        let active = goal.status == "active"
        return Button { selected = goal } label: {
            HStack(spacing: 7) {
                Image(systemName: active ? "circle" : goal.status == "failed" ? "xmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(active ? tint : goal.status == "failed" ? .red : .mintGlow)
                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.title).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    if let category { Text(category.title).font(.caption2).foregroundStyle(.secondary) }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }.padding(9).frame(maxWidth: .infinity, minHeight: 44)
                .background(tint.opacity(0.23), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
            .accessibilityValue(active ? L.pending : goal.status == "failed" ? L.failed : L.completed)
    }
}

struct CreateGoal: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) var dismiss
    let categories: [Category]
    @State private var title = ""
    @State private var category = ""
    @State private var period: Period

    init(categories: [Category], period: Period) {
        self.categories = categories
        _period = State(initialValue: period)
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                TextField(L.title, text: $title).privacySensitive()
                Picker(L.period, selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.navigationLink)
                if !categories.isEmpty {
                    Picker(L.category, selection: $category) {
                        Text(L.none).tag("")
                        ForEach(categories) { item in
                            Text(item.title).foregroundStyle(Color.habit(item.color)).tag(item.id)
                        }
                    }.pickerStyle(.navigationLink).privacySensitive()
                }
                Button(L.save) {
                    let date = Date()
                    let goal = Goal(id: UUID().uuidString.lowercased(), title: trimmed,
                                    period: period, key: period.key(date),
                                    category: category.isEmpty ? nil : category, status: "active")
                    if store.submit(Edit(day: Day.key(date), kind: "create", goal: goal), success: true) {
                        dismiss()
                    }
                }.disabled(trimmed.isEmpty || trimmed.count > 240 || store.snapshot?.slots == 0)
                    .listRowBackground(Color.ice.opacity(0.24).clipShape(Capsule()))
                if trimmed.count > 240 { Text("\(trimmed.count) / 240").foregroundStyle(.red) }
            }.navigationTitle(L.newGoal)
        }
    }
}
