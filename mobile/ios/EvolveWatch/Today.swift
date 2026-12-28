import SwiftUI

@main
struct EvolveApp: App {
    @StateObject private var store = WatchStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if let snapshot = store.snapshot {
                    // Redact the content inside each page. Redacting the TabView
                    // itself drops native Crown scrolling when watchOS resumes it.
                    TabView(selection: $store.page) {
                        NavigationStack { Today(data: snapshot) }.tag(0)
                        NavigationStack { Goals(data: snapshot) }.tag(1)
                        NavigationStack { CheckInView(check: snapshot.check) }.tag(2)
                    }
                    .tabViewStyle(.page)
                    .id(store.journal.base.scope + snapshot.day)
                } else {
                    ScrollView {
                        Image(systemName: "applewatch")
                            .font(.title2).foregroundStyle(Color.ice)
                        Text("Evolve").font(.headline)
                        Text(L.setup).font(.footnote).foregroundStyle(.secondary)
                        Button(L.retry) { store.request() }.tint(.ice)
                    }.multilineTextAlignment(.center)
                }
            }
            .environmentObject(store)
            .onOpenURL { url in
                guard url.scheme == "evolve-watch" else { return }
                store.page = url.host == "goals" ? 1 : url.host == "check-in" ? 2 : 0
                store.request()
            }
            .onChange(of: phase) { _, value in
                if value == .active { store.request() }
            }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    if !Task.isCancelled {
                        if store.journal.pending.isEmpty && store.snapshot != nil { store.refresh() }
                        else { store.request() }
                    }
                }
            }
            .alert(L.error, isPresented: $store.error) {}
            .alert(L.rejected, isPresented: Binding(get: { store.journal.warning },
                set: { if !$0 { store.dismissWarning() } })) {}
        }
    }
}

struct Mark: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(i == 1 ? Color.ice : .white)
                    .frame(width: i == 1 ? 12 : 18, height: 3)
                    .offset(x: CGFloat(2 - i) * 2)
            }
        }.frame(width: 22).accessibilityHidden(true)
    }
}

struct Wave: View {
    var body: some View {
        Canvas { context, size in
            for i in 0..<18 {
                let t = CGFloat(i) / 17
                let w = size.width, h = size.height
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h * (0.25 + 0.6 * t)))
                path.addCurve(to: CGPoint(x: w, y: h * (0.65 - t * 0.55)),
                              control1: CGPoint(x: w * 0.52, y: h * (1.3 - t * 0.5)),
                              control2: CGPoint(x: w * 0.62, y: h * (-0.5 + t)))
                context.stroke(path, with: .linearGradient(Gradient(colors: [.iris, .ice]),
                    startPoint: .zero, endPoint: CGPoint(x: w, y: 0)), lineWidth: 0.6)
            }
        }.opacity(0.52).accessibilityHidden(true)
    }
}

struct Today: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.layoutDirection) var direction
    let data: Snapshot
    @State private var selected: Habit?
    @State private var actions: Habit?
    @State private var reveal = false

    private var summary: Summary { data.summary }
    private var complete: Bool { summary.total > 0 && summary.remaining == 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 5) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(complete ? L.allDone : L.today).font(.system(.headline, design: .rounded))
                            .lineLimit(2).minimumScaleFactor(0.76)
                        Text("\(summary.done) / \(summary.total)")
                            .font(.system(.title3, design: .rounded).bold())
                            .contentTransition(.numericText())
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    ZStack {
                        Circle().fill(.black.opacity(0.8))
                        Dial(progress: reveal ? summary.fraction : 0, tint: complete ? .mintGlow : .ice,
                             width: 4, ticks: true)
                        if complete {
                            Image(systemName: "checkmark").bold().foregroundStyle(Color.mintGlow)
                                .symbolEffect(.bounce, value: complete && !reduceMotion)
                                .transition(.scale)
                        } else {
                            Text(summary.fraction, format: .percent.precision(.fractionLength(0)))
                                .font(.system(.footnote, design: .rounded).bold())
                                .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).padding(10)
                        }
                    }.frame(width: 64, height: 64)
                }
                .padding(.leading, 9).padding(.trailing, 4).padding(.vertical, 4)
                .background { Wave().padding(.leading, 4).mask(LinearGradient(colors: [.clear, .white], startPoint: .leading, endPoint: .trailing)) }
                .background(LinearGradient(colors: [.iris.opacity(0.2), .ice.opacity(0.21)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityElement(children: .combine)
                .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { reveal = true } }
                .animation(reduceMotion ? nil : .spring(duration: 0.42), value: summary)
                if !store.journal.pending.isEmpty || data.day != store.journal.base.snapshot?.day {
                    Button { store.request() } label: {
                        Label(store.journal.pending.isEmpty ? L.waiting : "\(L.changes) · \(store.journal.pending.count)",
                              systemImage: "icloud.and.arrow.up").font(.caption2)
                    }.buttonStyle(.plain).foregroundStyle(Color.ice)
                }
                if data.habits.isEmpty {
                    Text(L.empty).font(.footnote).foregroundStyle(.secondary).padding(.vertical)
                }
                ForEach(data.habits) { habit in
                    HabitRow(habit: habit) {
                        if habit.automatic { actions = habit }
                        else if habit.target != nil { selected = habit }
                        else { mark(habit, habit.done ? "" : "done") }
                    } more: { actions = habit }
                }
            }
            .padding(.bottom, 24)
            .privacySensitive()
        }
        .toolbar {
            // The system clock can stay on the right when the app alone
            // switches to Arabic. Leave the system bar clear in that case.
            if direction == .leftToRight {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 5) {
                        Mark()
                        Text(store.now, format: .dateTime.weekday(.abbreviated).day())
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }.frame(maxWidth: 92)
                }
            }
        }
        .sheet(item: $selected) { TargetEditor(habit: $0) }
        .confirmationDialog(actions?.title ?? "", isPresented: Binding(
            get: { actions != nil }, set: { if !$0 { actions = nil } }),
            titleVisibility: .visible, presenting: actions) { h in
            if !h.done { Button(L.done) { mark(h, "done") } }
            if h.status != "missed" { Button(L.missed, role: .destructive) { mark(h, "missed") } }
            if !h.status.isEmpty && (!h.automatic || h.manual) {
                Button(h.automatic ? L.resume : L.undo) { mark(h, "") }
            }
        } message: { h in
            if h.automatic { Text(L.override) }
        }
    }

    private func mark(_ habit: Habit, _ status: String) {
        store.submit(Edit(kind: "habit", id: habit.id, status: status), success: status == "done")
    }
}

struct HabitRow: View {
    let habit: Habit
    let tap: () -> Void
    let more: () -> Void

    private var tint: Color { Color.habit(habit.color) }
    private var detail: String? {
        if let target = habit.target {
            return "\(habit.amount.formatted()) / \(habit.limit ? "≤" : "")\(target.formatted()) \(habit.unit ?? "")"
        }
        if habit.automatic {
            if habit.manual { return L.manual }
            if habit.unknown { return L.unknown }
            if let fraction = habit.fraction, habit.status.isEmpty {
                return fraction.formatted(.percent.precision(.fractionLength(0))) + " · " + L.automatic
            }
            return L.automatic
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: tap) {
                HStack(spacing: 7) {
                    ZStack {
                        if let fraction = habit.fraction, habit.status.isEmpty {
                            Dial(progress: fraction, tint: tint, width: 3)
                        } else if let target = habit.target, !habit.done {
                            Dial(progress: habit.amount / target, tint: tint, width: 3)
                        } else {
                            Circle().stroke(tint, lineWidth: 1.5)
                        }
                        if habit.done {
                            Circle().fill(tint)
                            Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.black)
                        } else if habit.status == "missed" {
                            Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.red)
                        } else if habit.automatic {
                            Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(tint)
                        }
                    }.frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(habit.title).font(.system(.callout, design: .rounded).weight(.semibold))
                            .lineLimit(3).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                        if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
                    }.opacity(habit.done ? 0.72 : 1)
                    Spacer(minLength: 0)
                }.padding(.leading, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityValue(habit.done ? L.done : habit.status == "missed" ? L.missed : L.pending)
            if habit.target == nil && !habit.automatic {
                Button(action: more) {
                    Image(systemName: "ellipsis").font(.caption).foregroundStyle(.secondary)
                        .frame(width: 35, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(L.more + " " + habit.title)
            } else {
                Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 7).allowsHitTesting(false)
            }
        }.buttonStyle(.plain)
        .background(tint.opacity(habit.done ? 0.14 : 0.25), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct TargetEditor: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) var dismiss
    let habit: Habit
    @State private var amount: Double
    @FocusState private var focused: Bool
    init(habit: Habit) {
        self.habit = habit
        _amount = State(initialValue: habit.amount)
    }
    var body: some View {
        let step = habit.step ?? 1
        let target = habit.target ?? 1
        ScrollView {
            Text(habit.title).font(.headline).multilineTextAlignment(.center).privacySensitive()
            HStack(spacing: 4) {
                Button { amount = max(0, amount - step) } label: { Image(systemName: "minus") }.frame(width: 38)
                ZStack {
                    Dial(progress: amount / target, tint: Color.habit(habit.color))
                    Text(amount, format: .number).font(.title3.bold()).minimumScaleFactor(0.45)
                        .lineLimit(1).padding(7).contentTransition(.numericText())
                }.frame(height: 65).privacySensitive()
                Button { amount += step } label: { Image(systemName: "plus") }.frame(width: 38)
            }
            .focusable().focused($focused).onAppear { focused = true }
            .digitalCrownRotation($amount, from: 0, through: max(1000000, target * 100), by: step,
                                  sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            Text("\(habit.limit ? "≤" : "≥") \(target.formatted()) \(habit.unit ?? "")").font(.footnote).privacySensitive()
            Button(L.save) {
                if store.submit(Edit(kind: "amount", id: habit.id, amount: amount), success: true) { dismiss() }
            }.tint(.ice)
        }
    }
}
