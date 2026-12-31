import A31Core
import SwiftUI

struct HomeView: View {
    enum Sheet: Identifiable {
        /// Mit Fotos: gleich lesen. Leer: erst Kamera oder Fotos wählen.
        case scan([Data])
        case shift(DayKey)
        var id: String {
            switch self {
            case .scan: return "scan"
            case .shift(let day): return "shift-\(day)"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @Environment(\.scenePhase) private var phase
    /// Tag, der gerade zu sehen ist; steuert Wochenleiste und Karte gemeinsam
    @State private var day: DayKey? = Dates.dayKey(Date())
    @State private var sheet: Sheet?
    @State private var camera = false
    @State private var photos: [Data] = []
    @State private var pull = PullProgress()
    @State private var rewind = 0
    @State private var topHeight: CGFloat = 0
    @State private var strip = Strip.clear
    @State private var night = Daylight.isNight(Date())

    /// Fläche hinter Uhrzeit und Akku, je nachdem, was gerade darunter liegt
    private enum Strip { case clear, day, page }

    private var focus: DayKey { day ?? model.today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    top.zIndex(1) // Pfoten und Decke hängen über die Kante der Fläche darunter
                    page
                }
                .pullDamped()
            }
            .scrollIndicators(.never)
            .background(Theme.day.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { backToToday }
            .tabScreen(.home, atTop: reset)
            .onScrollGeometryChange(for: Strip.self) { [topHeight] g in
                let y = g.contentOffset.y + g.contentInsets.top
                return y <= 2 ? .clear : y < topHeight ? .day : .page
            } action: { _, new in withAnimation(.easeOut(duration: 0.18)) { strip = new } }
            .pullsSettings(pull)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0)
                    .background((strip == .page ? Theme.background : Theme.day).opacity(strip == .clear ? 0 : 0.92), ignoresSafeAreaEdges: .top)
            }
        }
        .task(id: phase) {
            while phase == .active, !Task.isCancelled {
                night = Daylight.isNight(Date())
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onAdd(.home) { sheet = .shift(focus) }
        .onChange(of: model.today) { old, new in if day == old { day = new } } // über Mitternacht offen
        .sheet(item: $sheet) { s in
            switch s {
            case .scan(let pages): ScanView(photos: pages) { monday in goTo(weekOf: monday) }
            case .shift(let d): ShiftEditor(day: d) { day = $0 }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            // Erst wenn die Kamera zu ist, kann das Blatt zum Prüfen aufgehen
            guard !photos.isEmpty else { return }
            sheet = .scan(photos)
            photos = []
        } content: {
            PlanCamera { data in
                photos = data.map { [$0] } ?? []
                camera = false
            }
        }
        .onChange(of: bar.showWeek) { _, monday in
            guard let monday else { return }
            bar.showWeek = nil
            goTo(weekOf: monday)
        }
    }

    /// Bewegung nur, solange die Startseite wirklich zu sehen ist
    private var moving: Bool { bar.tab == .home && !bar.settingsOpen }

    private var greeting: String {
        let first = model.name?.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? Dates.greeting(Date()) : "\(Dates.greeting(Date())), \(first)"
    }

    /// Reiter noch einmal angetippt, die Seite steht schon oben: Karten zurück auf die erste, Tag zurück auf heute.
    private func reset() {
        rewind += 1
        goToday()
    }

    private func goToday() { withAnimation(.smooth) { day = model.today } }

    /// Nach dem Scannen die erste Schicht der gelesenen Woche zeigen.
    private func goTo(weekOf monday: DayKey) {
        let days = Dates.week(of: monday)
        let target = days.contains(model.today) ? model.today : days.first { model.shift(on: $0) != nil } ?? monday
        withAnimation(.smooth) { day = target }
    }

    // MARK: Oben

    /// Begrüßung und der Tag, bis an den oberen Rand.
    private var top: some View {
        let look = DayLook(focus, model: model)
        let snow = look.snow
        let weeks = Dates.daysBetween(Dates.monday(of: model.today), Dates.monday(of: focus)) / 7
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                // Immer eine Zeile, lange Namen enden mit „…“
                Text(greeting).font(.app(24, .bold, relativeTo: .title)).lineLimit(1).truncationMode(.tail).accessibilityLabel(greeting).accessibilityValue(look.weather.map { "Wetter: \($0.label)" } ?? "").accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                SettingsButton(progress: pull, onDisc: SkyDisc.isLit(model.weather))
            }
            .foregroundStyle(Theme.onDay)
            .padding(.horizontal, Theme.screenPadding)
            // Welche Woche und woher die Schicht kommt, in einer Zeile unter dem Gruß
            Text([Dates.weekRelativeLabel(weeks), look.caption].compactMap { $0 }.joined(separator: " · "))
                .font(.app(14, .medium, relativeTo: .footnote)).lineLimit(1).minimumScaleFactor(0.85)
                .foregroundStyle(Theme.onDay).opacity(0.75)
                .contentTransition(.opacity)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, -4)
            DayPager(day: $day, edit: { sheet = .shift($0) }).padding(.top, 16)
        }
        .padding(.bottom, -DayPager.overhang)
        .background {
            if snow {
                Group {
                    if look.season == .newYearsEve { Fireworks() } else { Snowfall(clear: 85, confetti: look.season == .newYear) }
                }
                .padding(.top, -70).transition(.opacity)
            }
        }
        .background {
            if let weather = look.weather {
                WeatherScene(look: weather.look, night: weather.night, running: moving).padding(.top, -70).id(weather.look).transition(.opacity)
            }
        }
        .background(alignment: .topTrailing) {
            SkyDisc(weather: model.weather, night: night, running: moving) // an allen Tagen gleich, er zeigt das Jetzt
                .offset(x: 52, y: -110)
        }
        .animation(.easeOut(duration: 0.25), value: snow)
        .animation(.easeOut(duration: 0.4), value: look.weather)
        .animation(.easeOut(duration: 0.4), value: night)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
    }

    // MARK: Darunter

    /// Woche und Kacheln auf einer eigenen Fläche mit runden Ecken.
    private var page: some View {
        let monday = Dates.monday(of: focus)
        return VStack(spacing: 0) {
            Pill(text: "KW \(Dates.isoWeek(monday))", ink: Theme.navy, fill: Theme.sky)
                .contentTransition(.opacity)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kalenderwoche \(Dates.isoWeek(monday))")
                .frame(maxWidth: .infinity)
            WeekStrip(day: $day).padding(.top, 18) // die Pille steht mittig zwischen Kante und Tagen
            nowSection.padding(.horizontal, Theme.screenPadding).padding(.top, 22)
            guideSection.padding(.top, 30)
            if model.weather != nil { WeatherCredit().padding(.top, 22) }
        }
        .padding(.top, 18)
        .padding(.bottom, 24)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Theme.heroRadius, topTrailingRadius: Theme.heroRadius, style: .continuous)
                .fill(Theme.background)
                .shadow(color: Theme.navy.opacity(0.10), radius: 10, y: -4)
                .padding(.bottom, -1500) // auch beim Ziehen am unteren Ende keine Lücke
        }
    }

    // MARK: Was jetzt?

    private var nowSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SerifHeading(before: "Was ", serif: "jetzt", after: "?").foregroundStyle(Theme.text)
            HStack(spacing: 12) {
                scanTile
                VStack(spacing: 12) {
                    trackingTile
                        .overlay(alignment: .topTrailing) {
                            TabIcon(tab: .times).stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                                .foregroundStyle(Theme.navy)
                                .frame(width: 28, height: 28)
                                .padding(.top, 9).padding(.trailing, 11)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                        .deco(80, Theme.decoOnSky, x: 18, y: -30)
                        .background(Theme.sky)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    smallTile("Logbuch", "Neuer Eintrag", ink: Theme.text, label: "Logbuch: neuer Eintrag") { bar.add(on: .log) }
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "square.and.pencil").font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.onPrimary)
                                .frame(width: 28, height: 28)
                                .padding(.top, 8).padding(.trailing, 11)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                        .deco(86, Theme.primary, x: 20, y: -32)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var guideSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SerifHeading(before: "So ", serif: "geht’s").foregroundStyle(Theme.text).padding(.horizontal, Theme.screenPadding)
            GuideCards(rewind: rewind)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Starten, pausieren, fortsetzen und beenden. Gestempelt wird erst nach der Rückfrage.
    @ViewBuilder
    private var trackingTile: some View {
        let state = model.tracking
        if state.status == .free {
            smallTile("Zeiterfassung", "Starten", icon: "play.fill", ink: Theme.navy, label: "Zeiterfassung: Schicht starten") { model.ask(.startShift) }
        } else {
            let title = state.status == .onBreak ? "Pause läuft" : "Arbeit läuft"
            Button { bar.select(.times) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.app(13, .semibold, relativeTo: .footnote)).opacity(0.85)
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        Text(state.clock(t.date)).font(.app(22, .bold, relativeTo: .title3)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 54) // Platz für die Knöpfe
                }
                .foregroundStyle(Theme.navy)
                .padding(.vertical, 14).padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableCard())
            .accessibilityLabel(state.since.map { "\(title), Schicht seit \(Dates.time($0)) Uhr" } ?? title)
            .accessibilityHint("Öffnet die Zeiterfassung")
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 10) {
                    ForEach(TrackingState.allowed(state.status)) { trackingButton($0) }
                }
                .padding(14)
            }
        }
    }

    private func trackingButton(_ action: TrackingAction) -> some View {
        Button { model.ask(action) } label: {
            Image(systemName: action.icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.text)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44).background(Theme.surface, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressableCard())
        .accessibilityLabel(action.buttonLabel)
    }

    /// Die Karte öffnet die Auswahl, der runde Knopf darauf gleich die Kamera.
    private var scanTile: some View {
        Button { sheet = .scan([]) } label: {
            VStack(alignment: .leading, spacing: 2) {
                ScanningBear(color: model.mascot)
                    .frame(maxWidth: .infinity, minHeight: 108, maxHeight: 126)
                    .padding(.leading, 24)
                Spacer(minLength: 8)
                Text("Plan scannen").font(.app(22, .bold, relativeTo: .title3))
                Text("Deine Schichten übernehmen").font(.app(14, relativeTo: .footnote))
            }
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 232, maxHeight: .infinity, alignment: .topLeading)
            .deco(130, Theme.decoOnTint, .bottomTrailing, x: 50, y: 40)
            .background(Theme.tint)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(PressableCard())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan scannen, deine Schichten übernehmen")
        .accessibilityAddTraits(.isButton)
        .overlay(alignment: .topLeading) {
            Button { if PlanCamera.isAvailable { camera = true } else { sheet = .scan([]) } } label: {
                Image(systemName: "camera").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
                    .frame(width: 54, height: 54).background(Theme.surface, in: Circle())
                    .shadow(color: Theme.navy.opacity(0.18), radius: 6, y: 3)
                    // Die ganze Ecke gehört zur Kamera, sonst öffnet ein Tipp knapp daneben die Auswahl
                    .padding(12).padding([.trailing, .bottom], 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableCard())
            .accessibilityLabel("Plan sofort fotografieren")
        }
    }

    private func smallTile(_ top: String, _ title: String, icon: String? = nil, ink: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Text(top).font(.app(13, .semibold, relativeTo: .footnote)).opacity(0.85)
                Spacer(minLength: 12)
                HStack(alignment: .bottom) {
                    Text(title).font(.app(19, .bold, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    if let icon { Image(systemName: icon).font(.system(size: 18, weight: .semibold)) }
                }
            }
            .foregroundStyle(ink)
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 88, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableCard())
        .accessibilityLabel(label)
    }

    // MARK: Zurück zu heute

    @ViewBuilder
    private var backToToday: some View {
        if focus != model.today {
            Button(action: goToday) {
                Label("Zurück zu heute", systemImage: "arrow.uturn.backward")
                    .font(.app(15, .semibold)).foregroundStyle(Theme.onPrimary)
                    .padding(.horizontal, 20).frame(minHeight: 46)
                    .background(Theme.primary, in: Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            }
            .buttonStyle(PressableCard())
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Was an einem Tag zu sehen ist: Schicht, Bär, Weihnachtsbaum und Schnee.
@MainActor
private struct DayLook {
    let own: Shift?
    let season: BearSeason
    let motif: Shift.Motif?
    let festive: Bool
    let snow: Bool
    /// Echtes Wetter, nur heute
    let weather: HomeWeather?
    /// Hinter der Schrift fällt etwas, sie braucht einen ruhigen Grund
    var veiled: Bool { snow || weather?.look.falls == true }
    /// Die Schicht mit Uhrzeit und Pillen. Heute frei und morgen Schicht: die von morgen.
    /// An allen anderen freien Tagen ruht sich der Bär einfach aus.
    let shown: Shift?
    /// Woher die Schicht kommt
    let caption: String?
    /// Heute frei: wann die nächste Schicht ist
    let upcoming: String?

    init(_ day: DayKey, model: AppModel) {
        own = model.shift(on: day)
        season = BearSeason.on(day)
        motif = own == nil ? .dayOff : own?.motif
        festive = motif != nil && season.isFestive
        weather = day == model.today ? model.weather : nil
        // Mit echtem Wetter schneit es nur, wenn es wirklich schneit. Feuerwerk und Konfetti bleiben.
        snow = (festive || (motif == .dayOff && season.isWinter)) && (!model.showsWeather || season.isTurnOfYear)
        let next = own == nil && day == model.today ? model.nextShift(after: Date()) : nil
        shown = own ?? next.flatMap { Dates.dayKey($0.start) <= Dates.addDays(day, 1) ? $0 : nil }
        caption = own.map(Self.caption)
        upcoming = own != nil || day != model.today ? nil
            : next.map { "Nächste Schicht: \(Dates.weekdayDayMonth(Dates.dayKey($0.start)))" } ?? "Keine weitere Schicht"
    }

    private static func caption(_ s: Shift) -> String {
        if let c = s.conflict { return c.cancelled ? "Im neuen Plan gestrichen" : "Neuer Plan: \(Dates.timeRange(c.start, c.end))" }
        guard let note = s.note, !note.isEmpty else { return origin(s) }
        return "\(origin(s)) · \(note)"
    }

    private static func origin(_ s: Shift) -> String {
        guard let own = s.own else { return s.isCancelled ? "Gestrichen" : "Laut Schichtplan" }
        if let sick = s.sick { return "Krank ab \(Dates.time(sick.from))" }
        if own.isSick { return "Krank" }
        switch own.kind {
        case .off: return "Frei"
        case .changed: return "Von dir geändert"
        case .added: return "Von dir eingetragen"
        }
    }
}

/// Wochenleiste zum Blättern. Rastet auf ganzen Wochen ein.
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    @Binding var day: DayKey?
    @State private var week: DayKey?

    /// Gleich an der richtigen Stelle beginnen, ohne sichtbaren Sprung.
    init(day: Binding<DayKey?>) {
        _day = day
        _week = State(initialValue: Dates.monday(of: day.wrappedValue ?? Dates.dayKey(Date())))
    }

    private var weeks: [DayKey] {
        let first = Dates.monday(of: Dates.addDays(model.today, -AppModel.reach))
        return (0...(2 * AppModel.reach / 7)).map { Dates.addDays(first, 7 * $0) }
    }

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", "Vorige Woche", -1)
            Pager(items: weeks, current: $week) { monday in
                HStack(spacing: 6) {
                    ForEach(Dates.week(of: monday), id: \.self) { cell($0) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            arrow("chevron.right", "Nächste Woche", 1)
        }
        .onChange(of: day) { _, new in
            guard let new, Dates.monday(of: new) != week else { return }
            withAnimation(.smooth) { week = Dates.monday(of: new) }
        }
        .onChange(of: week) { _, new in
            // Von Hand geblättert: wie bei den Pfeilen auf den Montag der neuen Woche
            guard let new, let day, Dates.monday(of: day) != new else { return }
            self.day = clamp(new)
        }
    }

    private func clamp(_ d: DayKey) -> DayKey {
        min(max(d, Dates.addDays(model.today, -AppModel.reach)), Dates.addDays(model.today, AppModel.reach))
    }

    private func arrow(_ icon: String, _ label: String, _ weeks: Int) -> some View {
        Button {
            withAnimation(.smooth) { day = clamp(Dates.monday(of: day ?? model.today, movedBy: weeks)) }
        } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.border).frame(width: 28, height: 70).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func cell(_ d: DayKey) -> some View {
        let selected = d == (day ?? model.today)
        let shift = model.shift(on: d)
        let works = shift.map { !$0.isCancelled } ?? false
        let logged = model.logDays.contains(d)
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.smooth) { day = clamp(d) }
        } label: {
            VStack(spacing: 1) {
                Text(Dates.weekdayShort[Dates.weekday(d)]).font(.app(12, .medium, relativeTo: .caption))
                Text("\(Dates.dayNumber(d))").font(.app(17, .bold)).monospacedDigit()
                HStack(spacing: 3) {
                    if works { Circle().fill(selected ? Theme.onPrimary : Theme.text).frame(width: 6, height: 6) }
                    if logged { Circle().strokeBorder(Theme.sky, lineWidth: 1.6).frame(width: 6, height: 6) }
                }
                .frame(height: 7).padding(.top, 3)
            }
            .foregroundStyle(selected ? Theme.onPrimary : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(selected ? Theme.primary : .clear, in: Capsule())
            .overlay { Capsule().strokeBorder(selected ? Theme.primary : d == model.today ? Theme.text : Theme.border, lineWidth: 1.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(Dates.dayHeading(d))
        .accessibilityValue([works ? "Schicht" : nil, logged ? "Logbuch-Eintrag" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Der Tag mit Uhrzeit und Bär, seitlich von Tag zu Tag wischbar.
struct DayPager: View {
    @Environment(AppModel.self) private var model
    @Binding var day: DayKey?
    let edit: (DayKey) -> Void

    private var days: [DayKey] { (-AppModel.reach...AppModel.reach).map { Dates.addDays(model.today, $0) } }

    var body: some View {
        Pager(items: days, current: $day) { DayView(day: $0, edit: edit) }
        .scrollClipDisabled() // der Festschmuck ragt oben hinaus
        .frame(height: text + 80 + Self.overhang)
        .sensoryFeedback(.selection, trigger: day)
    }

    /// Feste Höhe für alle Tage, damit beim Wischen nichts springt. Der Platz für die Schrift wächst mit ihr,
    /// die 80 Punkte für Bär und Baum bleiben.
    @ScaledMetric(relativeTo: .body) private var text: CGFloat = 196
    /// So weit reicht der Tag über die Kante der Fläche darunter, für Pfoten und Decke
    static let overhang: CGFloat = 26
}

/// Jeder Tag hat denselben Aufbau, damit beim Wechseln nichts springt:
/// Tag mit Pillen, die Uhrzeit, unten Bär und Festschmuck.
private struct DayView: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    let edit: (DayKey) -> Void
    /// Zeilenhöhe des Tages, auch wenn ein langer Name kleiner wird
    @ScaledMetric(relativeTo: .title) private var title: CGFloat = 47

    var body: some View {
        let look = DayLook(day, model: model)
        let year = Dates.parts(Dates.startOfDay(day)).year
        let (own, season, motif, snow, shown) = (look.own, look.season, look.motif, look.veiled, look.shown)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(own == nil ? "Frei" : Dates.dayName(day, today: model.today))
                    .font(.serif(36)).lineLimit(1).minimumScaleFactor(0.5) // „Donnerstag“ weicht den Pillen
                    .background { if snow { SnowTextBackground() } }
                    .accessibilityLabel(own == nil ? "\(Dates.dayHeading(day)): Frei" : Dates.dayHeading(day))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let shown, shown.conflict == nil, !shown.isCancelled { DayPills(shift: shown).fixedSize() }
            }
            .frame(minHeight: title)
            .padding(.bottom, -9)
            if let shown {
                Spacer(minLength: 0)
                // Gehört zur Uhrzeit, deshalb gleich darüber
                if let upcoming = look.upcoming { small(upcoming, snow: snow).padding(.top, 8).padding(.bottom, -8) }
                // Mittig zwischen Tag und Bär: der leere Rand der Ziffern zählt nicht mit
                time(shown, muted: own == nil)
                    .padding(.top, look.upcoming == nil ? -18 : 0)
                    .padding(.bottom, -11)
                Spacer(minLength: 0)
                if shown.conflict != nil, let mine = shown.own, own != nil {
                    conflict(shown, own: mine)
                } else {
                    Color.clear.frame(height: 80) // Platz für Bär und Festschmuck
                }
            } else {
                if let upcoming = look.upcoming { small(upcoming, snow: snow).padding(.top, 22) }
                Spacer(minLength: 0)
            }
        }
        .padding(.bottom, 22)
        .foregroundStyle(Theme.onDay)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) { if shown == nil, look.weather == nil { DayOffCloud() } }
        // Der Bär sitzt oder liegt immer auf der Kante der Fläche darunter
        .overlay(alignment: .bottom) {
            if let bear = model.mascot, shown == nil {
                DayOffBear(season: season, color: bear, expanded: true)
                    .containerRelativeFrame(.horizontal) { width, _ in (width - 2 * Theme.screenPadding) * (look.festive ? DayOffBear.festiveShare : 1) }
                    .frame(maxWidth: .infinity, alignment: look.festive ? .leading : .center)
            } else if let bear = model.mascot, let motif {
                // Allein in der Mitte, neben dem Festschmuck links
                ShiftBear(motif: motif, season: season, color: bear)
                    .offset(x: look.festive || motif == .dayOff ? 0 : -8) // das Bild hat links etwas leeren Rand
                    .frame(maxWidth: .infinity, alignment: look.festive ? .leading : .center)
            }
        }
        // Der Festschmuck steht rechts daneben auf derselben Kante, ohne Bär in der Mitte
        .overlay {
            if look.festive {
                GeometryReader { g in
                    let left = !model.showsMascot ? (own == nil ? 0 : 46) : shown == nil ? g.size.width * DayOffBear.festiveShare : ShiftBear.width(motif)
                    let right = g.size.width - (own == nil ? 0 : 46) // links neben dem Stift
                    let width = min(shown == nil ? 144 : 120, right - left - 4)
                    FestiveScene(season: season, year: year).frame(width: width)
                        .position(x: (left + right) / 2, y: g.size.height - width * FestiveScene.standing)
                }
            }
        }
        // Freier Tag: eintragen geht über das Plus neben der Leiste
        .overlay(alignment: .bottomTrailing) {
            if own != nil && own?.conflict == nil { editButton.padding(.bottom, 14) }
        }
        .padding(.bottom, DayPager.overhang)
        .padding(.horizontal, Theme.screenPadding)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Zeilen

    /// Weiß mit dunklem Stift, hell wie dunkel gut zu sehen
    private var editButton: some View {
        Button { edit(day) } label: {
            Image(systemName: "pencil").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.navy)
                .frame(width: 42, height: 42).background(.white, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .contentShape(Rectangle().inset(by: -3))
        }
        .accessibilityLabel("Schicht ändern")
    }

    private func small(_ text: String, snow: Bool) -> some View {
        Text(text).font(.app(14, .medium, relativeTo: .footnote)).lineLimit(1).opacity(0.75)
            .background { if snow { SnowTextBackground() } }
    }

    private func time(_ s: Shift, muted: Bool) -> some View {
        Text(Dates.timeRange(s.start, s.end))
            .font(.app(64, .bold, relativeTo: .largeTitle)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.3) // füllt die Breite, auch auf dem iPhone SE
            .strikethrough(s.isCancelled)
            .foregroundStyle(muted || s.isCancelled ? Theme.onDay.mix(with: Theme.day, by: 0.3) : Theme.onDay)
            // Schein in der Farbe des Grundes, damit sie sich von Baum und Schnee abhebt
            .shadow(color: Theme.day, radius: 2)
            .shadow(color: Theme.day, radius: 7)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(s.isCancelled ? "Entfällt: \(Dates.timeRange(s.start, s.end)) Uhr" : "\(Dates.timeRange(s.start, s.end)) Uhr")
    }

    /// Rückfrage zum neuen Plan, anstelle des Bären
    @ViewBuilder
    private func conflict(_ s: Shift, own: Shift.Own) -> some View {
        if let c = s.conflict {
            HStack(spacing: 8) {
                Button("Plan nehmen") { model.change { try $0.removeOwnShift(own.id) } }
                    .foregroundStyle(Theme.onDayBox)
                    .frame(maxWidth: .infinity, minHeight: 46).background(Theme.dayBox, in: Capsule())
                Button("Meine behalten") { model.change { try $0.keepOwnShift(own.id, over: c) } }
                    .frame(maxWidth: .infinity, minHeight: 46).background(Theme.surface, in: Capsule())
                editButton
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .font(.app(15, .semibold))
            .buttonStyle(PressableCard())
        }
    }
}

/// Kleine Pille für Zeiten und Kalenderwoche, auf Wunsch mit Zeichen.
private struct Pill: View {
    var icon: String?
    let text: String
    var ink = Theme.onDayBox
    var fill = Theme.dayBox
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 30

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
            Text(text).font(.app(14, .semibold, relativeTo: .footnote)).monospacedDigit().lineLimit(1)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10).frame(height: height)
        .background(fill, in: Capsule())
    }
}

/// Zeit bis Beginn oder Ende und die Erinnerung, als Pillen in einer Zeile.
private struct DayPills: View {
    @Environment(AppModel.self) private var model
    let shift: Shift

    var body: some View {
        Row(shift: shift, reminder: model.reminder, wakes: model.wakes)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private struct Row: View {
        let shift: Shift
        let reminder: ReminderSetting
        let wakes: Bool

        var body: some View {
            TimelineView(.everyMinute) { t in HStack(spacing: 6) { pills(shift, now: t.date) } }
        }

        @ViewBuilder
        private func pills(_ s: Shift, now: Date) -> some View {
            if now < s.start {
                pill("hourglass", Dates.countdown(s.start.timeIntervalSince(now)), spoken: "bis Beginn")
            } else if now < s.end {
                pill("hourglass", Dates.countdown(s.end.timeIntervalSince(now)), spoken: "bis Ende")
            } else {
                pill("checkmark", "Vorbei", spoken: "")
            }
            // Höchstens eine zweite Pille: Ist der Wecker an, steht er anstelle der Mitteilung. Beides aus: keine
            if wakes {
                pill("alarm", time(s, before: reminder.wakeLeadMinutes), spoken: "Wecker")
            } else if reminder.enabled {
                pill("bell", time(s, before: reminder.leadMinutes), spoken: "Erinnerung")
            }
        }

        private func time(_ s: Shift, before minutes: Int) -> String { Dates.time(s.start.addingTimeInterval(-Double(minutes) * 60)) }

        private func pill(_ icon: String, _ value: String, spoken: String) -> some View {
            Pill(icon: icon, text: value)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(value) \(spoken)")
        }
    }
}
