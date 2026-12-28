import Foundation
import SwiftUI

enum Day {
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    static func key(_ date: Date = .now) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func weekday(_ date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }
}

// Only counts cross the app group boundary, even for rectangular complications.
struct Summary: Codable, Equatable {
    let day: String
    let done: Int
    let total: Int
    var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
    var remaining: Int { total - done }
}

extension Summary {
    static let defaults = UserDefaults(suiteName: "group.com.simo.evolve.verification")
    static let key = "watch.summary"
    static func read(on date: Date) -> Summary? {
        guard let data = defaults?.data(forKey: key),
              let record = try? JSONDecoder().decode(Self.self, from: data),
              record.day == Day.key(date) else { return nil }
        return record
    }
}

extension Color {
    static let ice = Color(red: 0.39, green: 0.86, blue: 1)
    static let iris = Color(red: 0.44, green: 0.51, blue: 1)
    static let mintGlow = Color(red: 0.34, green: 0.96, blue: 0.73)
    static func habit(_ color: Int) -> Color {
        // Preserve the selected hue; lift very dark choices against OLED black.
        let r = color >> 16 & 255, g = color >> 8 & 255, b = color & 255
        let lift = max(0, 112 - (r * 3 + g * 6 + b) / 10)
        return Color(red: Double(min(255, r + lift)) / 255,
                     green: Double(min(255, g + lift)) / 255,
                     blue: Double(min(255, b + lift)) / 255)
    }

}

struct Dial: View {
    let progress: Double
    var tint: Color = .ice
    var width: CGFloat = 5
    var ticks = false
    var body: some View {
        ZStack {
            if ticks {
                ForEach(0..<40, id: \.self) { i in
                    Capsule()
                        .fill(i % 5 == 0 ? tint : tint.opacity(0.35))
                        .frame(width: 1, height: i % 5 == 0 ? 4 : 2)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .rotationEffect(.degrees(Double(i) * 9))
                }
            }
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: width)
                Circle().trim(from: 0, to: max(0, min(progress, 1)))
                    .stroke(AngularGradient(colors: [tint.opacity(0.53), tint, tint],
                                            center: .center),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }.padding(width / 2 + (ticks ? 6 : 0))
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}
