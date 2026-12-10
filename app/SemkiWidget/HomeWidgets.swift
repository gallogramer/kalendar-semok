import SwiftUI
import WidgetKit

struct SemkiEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

/// Строит записи на ближайшие часы: в момент начала и конца каждой съёмки вид меняется сам.
struct SemkiProvider: TimelineProvider {
    func placeholder(in context: Context) -> SemkiEntry {
        SemkiEntry(date: Date(), snap: WidgetSnapshot.at(Date(), SharedBox.read()))
    }

    func getSnapshot(in context: Context, completion: @escaping (SemkiEntry) -> Void) {
        completion(SemkiEntry(date: Date(), snap: WidgetSnapshot.at(Date(), SharedBox.read())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SemkiEntry>) -> Void) {
        Task {
            let cal = await SharedBox.fetch()
            let now = Date()
            var moments: Set<Date> = [now]
            for s in cal?.shoots ?? [] {
                guard let a = s.startMin else { continue }
                for m in [a, s.endMin ?? a + 120] {
                    var dc = DateUtil.cal.dateComponents([.year, .month, .day], from: s.day)
                    dc.hour = m / 60; dc.minute = m % 60
                    if let d = DateUtil.cal.date(from: dc), d > now, d < now.addingTimeInterval(24 * 3600) {
                        moments.insert(d)
                    }
                }
            }
            // и каждый час — чтобы «окна» и полоска дня сдвигались
            for h in 1...6 { moments.insert(now.addingTimeInterval(Double(h) * 3600)) }
            moments.insert(DateUtil.add(1, to: DateUtil.today()).addingTimeInterval(60))
            let entries = moments.sorted().map { SemkiEntry(date: $0, snap: WidgetSnapshot.at($0, cal)) }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
        }
    }
}

struct NextShootWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: SemkiProvider()) { e in
            NextShootEntryView(e: e)
                .containerBackground(for: .widget) { WidgetBG() }
                .widgetURL(URL(string: "semki://today"))
        }
        .configurationDisplayName("Ближайшая съёмка")
        .description("Сколько осталось до съёмки, где и во сколько.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NextShootEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var mode
    private var glass: Bool { mode != .fullColor || WStyle.clearChosen }
    let e: SemkiEntry
    var body: some View {
        Group {
            if family == .systemMedium { NextMediumView(snap: e.snap, now: e.date) } else { NextSmallView(snap: e.snap, now: e.date) }
        }
        .environment(\.wGlass, glass)
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: SemkiProvider()) { e in
            DayEntryView(e: e)
                .containerBackground(for: .widget) { WidgetBG() }
                .widgetURL(URL(string: "semki://day"))
        }
        .configurationDisplayName("День")
        .description("Пары, съёмки и свободные окна на сегодня.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct DayEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var mode
    private var glass: Bool { mode != .fullColor || WStyle.clearChosen }
    let e: SemkiEntry
    var body: some View { DayView(snap: e.snap, now: e.date, large: family == .systemLarge).environment(\.wGlass, glass) }
}

struct LockShootWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lock", provider: SemkiProvider()) { e in
            LockEntryView(e: e)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(URL(string: "semki://today"))
        }
        .configurationDisplayName("Съёмка на экране блокировки")
        .description("Через сколько ближайшая съёмка.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct LockEntryView: View {
    @Environment(\.widgetFamily) var family
    let e: SemkiEntry
    var body: some View {
        switch family {
        case .accessoryCircular:
            LockCircleView(snap: e.snap, now: e.date)
        case .accessoryInline:
            if let n = e.snap.next, e.date < n.start {
                Label { Text(n.title + " через ") + Text(n.start, style: .relative) } icon: { Image(systemName: "camera.fill") }
            } else if let n = e.snap.next {
                Label(n.title + " — идёт", systemImage: "camera.fill")
            } else {
                Label("Съёмок нет", systemImage: "camera")
            }
        default:
            LockRectView(snap: e.snap, now: e.date)
        }
    }
}

struct NewShootWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "new", provider: SemkiProvider()) { _ in
            NewShootEntryView()
                .containerBackground(for: .widget) { WidgetBG() }
                .widgetURL(URL(string: "semki://new"))
        }
        .configurationDisplayName("Новая съёмка")
        .description("Одно нажатие — и открыта пустая карточка съёмки.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct NewShootEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var mode
    private var glass: Bool { mode != .fullColor || WStyle.clearChosen }
    var body: some View {
        if family == .accessoryCircular { NewShootCircleView() } else { NewShootSmallView().environment(\.wGlass, glass) }
    }
}
