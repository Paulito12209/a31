import A31Core
import SwiftUI
import WidgetKit

@main
struct A31Widgets: WidgetBundle {
    var body: some Widget {
        NextShiftWidget()
        ShiftCountdownActivity()
        TrackingActivity()
    }
}

struct NextShiftWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextShift", provider: NextShiftProvider()) { entry in
            NextShiftView(entry: entry)
                .containerBackground(for: .widget) { NextShiftBackground(weather: entry.weather) }
        }
        .configurationDisplayName("Nächste Schicht")
        .description("Zeigt deine nächste Schicht, breit auch die drei danach.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NextShiftEntry: TimelineEntry {
    enum Content: Equatable {
        case shift(NextShift)
        /// Die App hat noch nichts bereitgelegt
        case openApp
    }

    let date: Date
    let content: Content
    var following: [ShiftTime] = []
    /// `nil`: nicht eingeschaltet, oder A31 war seit einem Tag nicht offen
    var weather: HomeWeather?
}

struct NextShiftProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextShiftEntry { example }

    func getSnapshot(in context: Context, completion: @escaping (NextShiftEntry) -> Void) {
        SharedTheme.apply()
        let entry = entries(from: Date())[0]
        if context.isPreview, entry.content == .openApp || entry.content == .shift(.none) { return completion(example) }
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextShiftEntry>) -> Void) {
        SharedTheme.apply()
        let now = Date()
        // Spätestens in einer Woche neu rechnen; Änderungen in der App laden das Widget sofort neu
        completion(Timeline(entries: entries(from: now), policy: .after(now.addingTimeInterval(7 * 24 * Dates.hour))))
    }

    private func entries(from now: Date) -> [NextShiftEntry] {
        guard let shifts = SharedShifts.load() else { return [NextShiftEntry(date: now, content: .openApp)] }
        let steps = NextShift.steps(shifts, from: now), sky = WeatherForecast.steps(SharedWeather.load(), from: now)
        // Neues Bild, sobald sich die Schicht oder das Wetter ändert
        return Set(steps.map(\.date) + sky.map(\.date)).sorted().compactMap { date in
            guard let step = steps.last(where: { $0.date <= date }) else { return nil }
            return NextShiftEntry(date: date, content: .shift(step.state), following: step.following, weather: sky.last { $0.date <= date }?.weather)
        }
    }

    /// Beispiel für die Widget-Auswahl
    private var example: NextShiftEntry {
        let today = Dates.dayKey(Date())
        func shift(_ days: Int, _ from: String, _ to: String) -> ShiftTime {
            let day = Dates.addDays(today, days)
            return ShiftTime(start: Dates.date(day, from), end: Dates.date(day, to))
        }
        return NextShiftEntry(date: Date(), content: .shift(.today(shift(0, "06:00", "14:30"))),
                              following: [shift(2, "13:30", "20:15"), shift(3, "06:00", "12:00"), shift(5, "09:00", "17:30")])
    }
}

/// Grund des Widgets, mit eingeschaltetem Wetter samt Himmel. iOS erlaubt hier nur ein stehendes Bild,
/// beim Wechsel blendet es weich über.
struct NextShiftBackground: View {
    let weather: HomeWeather?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.hero
            if let weather {
                ZStack(alignment: .topTrailing) {
                    Color.clear
                    if weather.look.showsSky {
                        // Gedämpft, denn die weiße Überschrift läuft darüber
                        SkyDisc(weather: weather, night: weather.night, still: true)
                            .scaleEffect(0.56).frame(width: 112, height: 112).opacity(0.3).offset(x: 34, y: -40)
                    }
                    // Größer gezeichnet und verkleinert: feiner als in der App, die Schrift bleibt gut lesbar
                    GeometryReader { area in
                        let fine = 0.6
                        WeatherScene(look: weather.look, night: weather.night, clear: 70, still: true)
                            .frame(width: area.size.width / fine, height: area.size.height / fine)
                            .scaleEffect(fine, anchor: .topLeading)
                    }
                    .opacity(0.8)
                }
                .environment(\.colorScheme, .dark) // der Grund ist immer dunkel
                .id(weather.label)
                .transition(.opacity)
            } else {
                Color.clear.deco(100, Theme.decoOnHero, x: 36, y: -42)
            }
        }
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            // Pflicht bei Apples Wetterdienst. Ein Tipp öffnet A31, dort steht der Link zu den Quellen.
            if weather != nil {
                Text("\u{F8FF} Weather").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.onHero.opacity(0.7))
                    .padding(.trailing, 16).padding(.bottom, 5)
                    .accessibilityLabel("Wetterdaten von Apple Weather")
            }
        }
    }
}

struct NextShiftView: View {
    let entry: NextShiftEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemMedium, showsShift {
                HStack(spacing: 14) {
                    next.frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(Theme.onHero.opacity(0.16)).frame(width: 1)
                    list.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                next
            }
        }
        .foregroundStyle(Theme.onHero)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var showsShift: Bool {
        switch entry.content {
        case .shift(.none), .openApp: false
        default: true
        }
    }

    /// Die nächsten drei Schichten als Zeilen
    @ViewBuilder
    private var list: some View {
        if entry.following.isEmpty {
            Text("Danach ist noch nichts geplant").font(.app(15, .medium, relativeTo: .subheadline)).opacity(0.85)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<3, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 2) }
                    if i < entry.following.count { row(entry.following[i]) } else { Color.clear.frame(height: 36) }
                }
            }
        }
    }

    private func row(_ s: ShiftTime) -> some View {
        let day = Dates.dayKey(s.start)
        return HStack(spacing: 9) {
            WeekdayChip(day: day)
            VStack(alignment: .leading, spacing: 0) {
                Text(Dates.timeRange(s.start, s.end)).font(.app(15, .semibold, relativeTo: .subheadline)).monospacedDigit()
                Text(Dates.dayMonthShort(day)).font(.app(13, relativeTo: .footnote)).opacity(0.85)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }

    private var next: some View {
        Group {
            switch entry.content {
            case .shift(.today(let s)):
                details(s) { Text("Heute").font(.app(19, .bold, relativeTo: .headline)) }
            case .shift(.later(let s)):
                details(s) { heading }
            case .shift(.none):
                message("Keine Schicht geplant")
            case .openApp:
                message("Bitte A31 einmal öffnen")
            }
        }
    }

    private var heading: some View {
        (Text("Nächste ").font(.app(19, .bold, relativeTo: .headline)) + Text("Schicht").font(.serif(22)))
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func details(_ s: ShiftTime, @ViewBuilder title: () -> some View) -> some View {
        let day = Dates.dayKey(s.start)
        return VStack(alignment: .leading, spacing: 0) {
            title()
            Spacer(minLength: 4)
            Text(Dates.time(s.start)).font(.app(42, .bold, relativeTo: .largeTitle)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("bis \(Dates.time(s.end)) Uhr").font(.app(14, relativeTo: .footnote)).opacity(0.85).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 7) {
                WeekdayChip(day: day)
                Text(Dates.dayMonthShort(day)).font(.app(14, .medium, relativeTo: .footnote)).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func message(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            Spacer(minLength: 4)
            Text(text).font(.app(20, .semibold, relativeTo: .title3)).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WeekdayChip: View {
    let day: DayKey
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Text(Dates.weekdayShort[Dates.weekday(day)])
            .font(.app(14, .semibold, relativeTo: .footnote))
            .foregroundStyle(mode == .fullColor ? Theme.navy : Color.white)
            .fixedSize().frame(minWidth: 20)
            .padding(.horizontal, 9).padding(.vertical, 3)
            // Eingefärbte Homescreens kennen nur Deckkraft, dort sonst nicht lesbar
            .background(mode == .fullColor ? Theme.sky : Color.white.opacity(0.2), in: Capsule())
    }
}
