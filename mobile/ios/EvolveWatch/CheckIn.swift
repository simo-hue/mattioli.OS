import SwiftUI

struct Expression: Shape {
    var score: Double
    var animatableData: Double {
        get { score }
        set { score = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let d = min(rect.width, rect.height)
        let bend = CGFloat(score - 5) / 5
        var path = Path()
        for x in [0.34, 0.66] {
            path.move(to: CGPoint(x: x * d, y: 0.33 * d))
            path.addLine(to: CGPoint(x: x * d, y: 0.42 * d))
        }
        let y = (0.66 - bend * 0.09) * d
        path.move(to: CGPoint(x: d * 0.28, y: y))
        path.addQuadCurve(to: CGPoint(x: d * 0.72, y: y),
                          control: CGPoint(x: d * 0.5, y: y + bend * 0.33 * d))
        return path
    }
}

struct CheckInView: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let check: CheckIn?
    @State private var score = 5.0
    @State private var mood = 5
    @State private var energy = false
    @State private var saved = false
    @State private var editing = false
    @FocusState private var focused: Bool
    private var value: Int { Int(score.rounded()) }
    private var tint: Color {
        if energy { return .mintGlow }
        return Color(hue: 0.73 - score * 0.027, saturation: 0.60, brightness: 1)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                if let check, !editing {
                    Image(systemName: "checkmark.seal.fill").font(.title).foregroundStyle(Color.mintGlow)
                    Text(saved ? L.saved : L.checkin).font(.headline)
                    metric(L.mood, check.mood, .ice)
                    metric(L.energy, check.energy, .mintGlow)
                    Button(L.update) { editing = true; energy = false; score = Double(check.mood) }.tint(.ice)
                } else {
                    Text(energy ? L.energy : L.mood).font(.system(.headline, design: .rounded))
                    HStack(spacing: 3) {
                        Button { score = max(0, score - 1) } label: { Image(systemName: "minus") }.frame(width: 36)
                        ZStack {
                            Dial(progress: score / 10, tint: tint, width: 3)
                            if energy {
                                Image(systemName: "bolt.fill").font(.title2)
                                    .foregroundStyle(tint)
                                    .scaleEffect(0.72 + score * 0.05)
                            } else {
                                Circle().fill(tint.gradient).padding(7)
                                Expression(score: score).stroke(.black, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .padding(7)
                            }
                        }.frame(width: 62, height: 62)
                            .animation(reduceMotion ? nil : .spring(duration: 0.25), value: score)
                            .accessibilityHidden(true)
                        Button { score = min(10, score + 1) } label: { Image(systemName: "plus") }.frame(width: 36)
                    }
                    .focusable().focused($focused)
                    .digitalCrownRotation($score, from: 0, through: 10, by: 1, sensitivity: .low,
                                          isContinuous: false, isHapticFeedbackEnabled: true)
                    .onAppear { focused = true }
                    Text("\(value) / 10").monospacedDigit().foregroundStyle(tint).font(.headline)
                    Button(energy ? L.save : L.next) {
                        if energy {
                            if store.submit(Edit(kind: "check", check: CheckIn(mood: mood, energy: value)), success: true) {
                                energy = false
                                saved = true
                                editing = false
                            }
                        } else {
                            mood = value
                            energy = true
                            score = Double(check?.energy ?? 5)
                            focused = true
                        }
                    }.tint(tint)
                    if energy {
                        Button { energy = false; score = Double(mood) } label: {
                            Label(L.mood + " · \(mood)", systemImage: "chevron.backward")
                        }.font(.caption)
                    }
                }
            }
            .padding(.bottom, 24)
            .privacySensitive()
        }
        .background(RadialGradient(colors: [tint.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 95))
    }

    private func metric(_ name: String, _ amount: Int, _ color: Color) -> some View {
        VStack(spacing: 3) {
            HStack { Text(name); Spacer(); Text("\(amount) / 10") }.font(.caption)
            ProgressView(value: Double(amount), total: 10).tint(color)
        }.padding(.horizontal, 10)
    }
}
