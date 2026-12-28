import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let summary: Summary?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, summary: Summary(day: Day.key(), done: 4, total: 6))
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Entry(date: .now, summary: .read(on: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let midnight = Day.calendar.dateInterval(of: .day, for: now)!.end
        completion(Timeline(entries: [Entry(date: now, summary: .read(on: now)),
                                      Entry(date: midnight, summary: nil)], policy: .after(midnight)))
    }
}

struct Face: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        let summary = entry.summary
        HStack(spacing: 7) {
            ZStack {
                Dial(progress: summary?.fraction ?? 0, width: 4)
                if let s = summary, s.total > 0 {
                    if s.remaining == 0 {
                        Image(systemName: "checkmark").bold()
                    } else {
                        Text("\(s.done)").font(.headline).monospacedDigit()
                    }
                } else {
                    Image(systemName: "bolt.fill")
                }
            }.widgetAccentable()
            if family == .accessoryRectangular {
                VStack(alignment: .leading) {
                    Text("Evolve").foregroundStyle(Color.ice).font(.headline).widgetAccentable()
                    if let s = summary {
                        Text(s.total == 0 ? L.rest : s.remaining == 0 ? L.allDone : "\(L.left)  \(s.remaining)")
                    } else {
                        Text(L.today)
                    }
                }.lineLimit(1).minimumScaleFactor(0.65)
                Spacer(minLength: 0)
            }
        }
        .privacySensitive()
        .containerBackground(.black, for: .widget)
        .widgetURL(URL(string: "evolve-watch://today"))
    }
}

@main
struct EvolveProgress: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EvolveProgress", provider: Provider()) { Face(entry: $0) }
            .configurationDisplayName("Evolve")
            .description(L.widget)
            .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}
