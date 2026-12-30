import A31Core
import SwiftUI

struct HomeView: View {
    enum Sheet: Identifiable {
        /// Mit Fotos: gleich lesen. Leer: erst Kamera oder Fotos wählen.
        case scan([Data])
        case guide
        case shift(DayKey)
        var id: String {
            switch self {
            case .scan: return "scan"
            case .guide: return "guide"
            case .shift(let day): return "shift-\(day)"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    /// Tag, der gerade zu sehen ist; steuert Wochenleiste und Karte gemeinsam
    @State private var day: DayKey? = Dates.dayKey(Date())
    @State private var sheet: Sheet?
    @State private var camera = false
    @State private var photos: [Data] = []
    @State private var pull = PullProgress()
    @State private var topHeight: CGFloat = 0
    @State private var strip = Strip.clear

    /// Fläche hinter Uhrzeit und Akku, je nachdem, was gerade darunter liegt
    private enum Strip { case clear, day, page }

    private var focus: DayKey { day ?? model.today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    top
                    page
                }
                // Zäher als sonst: der Inhalt folgt dem Finger beim Ziehen nach unten nur ein Stück
                .visualEffect { content, g in content.offset(y: -0.35 * max(0, g.frame(in: .scrollView).minY)) }
            }
            .scrollBounceBehavior(.always)
            .background(Theme.day.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { backToToday }
            .tabScreen(.home, atTop: goToday)
            .onScrollGeometryChange(for: Strip.self) { [topHeight] g in
                let y = g.contentOffset.y + g.contentInsets.top
                return y <= 2 ? .clear : y < topHeight ? .day : .page
            } action: { _, new in withAnimation(.easeOut(duration: 0.18)) { strip = new } }
            .pullAction(.top, distance: 200, progress: pull, action: bar.openSettings)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0)
                    .background((strip == .page ? Theme.background : Theme.day).opacity(strip == .clear ? 0 : 0.92), ignoresSafeAreaEdges: .top)
            }
            .overlay(alignment: .top) { PullHint(progress: pull) }
        }
        .onChange(of: model.today) { old, new in if day == old { day = new } } // über Mitternacht offen
        .sheet(item: $sheet) { s in
            switch s {
            case .scan(let pages): ScanView(photos: pages) { monday in goTo(weekOf: monday) }
            case .guide: GuideView()
            case .shift(let d): ShiftEditor(day: d) { day = $0 }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            // Erst wenn die Kamera zu ist, kann das Blatt zum Prüfen aufgehen
            guard !photos.isEmpty else { return }
            sheet = .scan(photos)
            photos = []
        } content: {
            PlanCamera { pages in
                photos = pages
                camera = false
            }
        }
        .onChange(of: bar.showWeek) { _, monday in
            guard let monday else { return }
            bar.showWeek = nil
            goTo(weekOf: monday)
        }
    }

    private var greeting: String {
        let first = model.name?.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? Dates.greeting(Date()) : "\(Dates.greeting(Date())), \(first)"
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
        let snow = DayLook(focus, model: model).snow
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Immer eine Zeile, lange Namen enden mit „…“
                Text(greeting).font(.app(24, .bold, relativeTo: .title)).lineLimit(1).truncationMode(.tail).accessibilityLabel(greeting).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                SettingsButton(progress: pull)
            }
            .foregroundStyle(Theme.onDay)
            .padding(.horizontal, Theme.screenPadding)
            DayPager(day: $day, edit: { sheet = .shift($0) }).padding(.top, 16)
        }
        .padding(.bottom, 22)
        .background {
            if snow { Snowfall(clear: 136).padding(.top, -70).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.25), value: snow)
        .deco(200, Theme.decoOnDay, x: 52, y: -110)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
    }

    // MARK: Darunter

    /// Woche und Kacheln auf einer eigenen Fläche mit runden Ecken.
    private var page: some View {
        let monday = Dates.monday(of: focus)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(Dates.weekRelativeLabel(Dates.daysBetween(Dates.monday(of: model.today), monday) / 7))
                    .font(.app(13, .medium, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                Text("KW \(Dates.isoWeek(monday))")
                    .font(.app(13, .semibold, relativeTo: .footnote)).foregroundStyle(Theme.navy)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Theme.sky, in: Capsule())
                    .accessibilityLabel("Kalenderwoche \(Dates.isoWeek(monday))")
            }
            .lineLimit(1)
            .contentTransition(.opacity)
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.screenPadding)
            WeekStrip(day: $day).padding(.top, 10)
            nowSection.padding(.horizontal, Theme.screenPadding).padding(.top, 22)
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
            trackingRow
            HStack(spacing: 12) {
                scanTile
                VStack(spacing: 12) {
                    smallTile("Schicht", "eintragen", icon: "plus", ink: Theme.navy, label: "Schicht eintragen für \(Dates.dayHeading(focus))") { sheet = .shift(focus) }
                        .deco(80, Theme.decoOnSky, x: 18, y: -30)
                        .background(Theme.sky)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    smallTile("So geht’s", "Anleitung", icon: "arrow.right", ink: Theme.text, label: "Anleitung: So geht’s") { sheet = .guide }
                        .deco(70, Theme.primary, x: 24, y: -24)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Nur solange die Zeit läuft, damit das Beenden nicht vergessen wird. Gestartet wird unter „Zeiten“.
    @ViewBuilder
    private var trackingRow: some View {
        let state = model.tracking
        if state.status != .free {
            Button { bar.select(.times) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "clock.fill").font(.system(size: 17, weight: .semibold))
                    Text(state.status == .onBreak ? "Pause läuft" : "Arbeit läuft")
                    if let since = state.breakSince ?? state.since { Text("seit \(Dates.time(since))").fontWeight(.regular).opacity(0.8) }
                }
            }
            .buttonStyle(PrimaryButton())
        }
    }

    /// Die Karte öffnet die Auswahl, der runde Knopf darauf gleich die Kamera.
    private var scanTile: some View {
        Button { sheet = .scan([]) } label: {
            VStack(alignment: .leading, spacing: 2) {
                ScanningBear(color: model.bearColor)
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
                    .contentShape(Circle())
            }
            .buttonStyle(PressableCard())
            .accessibilityLabel("Plan sofort fotografieren")
            .padding(12)
        }
    }

    private func smallTile(_ top: String, _ title: String, icon: String, ink: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Text(top).font(.app(13, .semibold, relativeTo: .footnote)).opacity(0.85)
                Spacer(minLength: 12)
                HStack(alignment: .bottom) {
                    Text(title).font(.app(19, .bold, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Image(systemName: icon).font(.system(size: 18, weight: .semibold))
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

/// Erscheint über der Begrüßung, während man nach unten zieht.
private struct PullHint: View {
    let progress: PullProgress

    var body: some View {
        Text("Weiter ziehen für Einstellungen")
            .font(.app(14, .semibold, relativeTo: .footnote)).foregroundStyle(Theme.onDay)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.top, 6)
            .opacity(min(1, max(0, (progress.value - 0.3) * 4)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Was an einem Tag zu sehen ist: Schicht, Bär, Weihnachtsbaum und Schnee.
@MainActor
private struct DayLook {
    let own: Shift?
    let season: BearSeason
    let motif: Shift.Motif?
    let christmas: Bool
    let snow: Bool

    init(_ day: DayKey, model: AppModel) {
        own = model.shift(on: day)
        season = BearSeason.on(day)
        motif = own == nil ? .dayOff : own?.motif
        christmas = motif != nil && season == .christmas
        snow = christmas || (motif == .dayOff && season.isWinter)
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
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.muted).frame(width: 28, height: 70).contentShape(Rectangle())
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

/// Der Tag mit Uhrzeit und Kästchen, seitlich von Tag zu Tag wischbar.
struct DayPager: View {
    @Environment(AppModel.self) private var model
    @Binding var day: DayKey?
    let edit: (DayKey) -> Void

    private var days: [DayKey] { (-AppModel.reach...AppModel.reach).map { Dates.addDays(model.today, $0) } }

    var body: some View {
        Pager(items: days, current: $day) { DayView(day: $0, edit: edit) }
        .frame(height: text + 56)
        .sensoryFeedback(.selection, trigger: day)
    }

    /// Feste Höhe für alle Tage, damit beim Wischen nichts springt. Der Platz für die Schrift wächst mit ihr,
    /// die 56 Punkte für Bär und Baum bleiben.
    @ScaledMetric(relativeTo: .body) private var text: CGFloat = 200
}

/// Jeder Tag hat denselben Aufbau, damit beim Wechseln nichts springt:
/// Tag, eine kleine Zeile, die Uhrzeit, unten die Kästchen.
private struct DayView: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    let edit: (DayKey) -> Void

    var body: some View {
        let look = DayLook(day, model: model)
        let (own, season, motif, snow) = (look.own, look.season, look.motif, look.snow)
        // Heute frei und morgen Schicht: die von morgen groß zeigen. Liegt sie weiter weg, steht sie nur in der kleinen Zeile.
        // An allen anderen freien Tagen ruht sich der Bär einfach aus.
        let next = own == nil && day == model.today ? model.nextShift(after: Date()) : nil
        let shown = own ?? next.flatMap { Dates.dayKey($0.start) <= Dates.addDays(day, 1) ? $0 : nil }
        VStack(alignment: .leading, spacing: 2) {
            Text(own == nil ? "Frei" : Dates.dayName(day, today: model.today))
                .font(.serif(36)).lineLimit(1)
                .background { if snow { SnowTextBackground() } }
                .padding(.trailing, 46)
                .accessibilityLabel(own == nil ? "\(Dates.dayHeading(day)): Frei" : Dates.dayHeading(day))
                .accessibilityAddTraits(.isHeader)
            caption(own, next: next, snow: snow)
            if let shown {
                Spacer(minLength: 0)
                // Groß und mittig: unter dem Baum, der Bär darf sie unten etwas verdecken. Am freien Tag zurückgenommen, sie gilt ja nicht heute
                time(shown, muted: own == nil)
                Color.clear.frame(height: 32)
                if shown.conflict != nil, let mine = shown.own, own != nil {
                    conflict(shown, own: mine)
                } else {
                    TimelineView(.everyMinute) { t in
                        stats(shown, now: t.date, motif: motif, season: season)
                    }
                }
            } else {
                Color.clear
                    .background { DayOffBear(season: season, color: model.bearColor, expanded: true).padding(.top, 6) }
            }
        }
        .foregroundStyle(Theme.onDay)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            // Freier Tag: eintragen geht über die Kachel unter der Karte
            if own != nil {
                Button { edit(day) } label: {
                    Image(systemName: "pencil").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text)
                        .frame(width: 46, height: 46).background(Theme.heroStat, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
                }
                .accessibilityLabel("Schicht ändern")
                .padding(.top, 12)
            } else {
                DayOffCloud()
            }
        }
        .background(alignment: .topTrailing) {
            if look.christmas && shown != nil { ChristmasTree(compact: motif == .dayOff).padding(.trailing, 58).padding(.top, motif == .dayOff ? 22 : 14) }
        }
        .padding(.horizontal, Theme.screenPadding)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Zeilen

    /// Die kleine Zeile unter dem Tag: woher die Schicht kommt oder wann die nächste ist.
    private func caption(_ own: Shift?, next: Shift?, snow: Bool) -> some View {
        let (text, icon) = captionText(own, next: next)
        return HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)).accessibilityHidden(true) }
            Text(text).font(.app(14, .medium, relativeTo: .footnote)).lineLimit(own == nil ? 2 : 1)
        }
        .opacity(0.75)
        .background { if snow { SnowTextBackground() } }
        .padding(.trailing, 46)
    }

    private func captionText(_ own: Shift?, next: Shift?) -> (String, String?) {
        guard let own else {
            if let next { return ("Nächste Schicht · \(Dates.weekdayDayMonth(Dates.dayKey(next.start)))", nil) }
            return (day == model.today ? "Keine weitere Schicht eingetragen" : "Keine Schicht eingetragen", nil)
        }
        if let c = own.conflict { return (c.cancelled ? "Im neuen Plan gestrichen" : "Neuer Plan: \(Dates.timeRange(c.start, c.end))", "exclamationmark.circle") }
        let (text, icon) = origin(own)
        guard let note = own.note, !note.isEmpty else { return (text, icon) }
        return ("\(text) · \(note)", icon)
    }

    private func origin(_ s: Shift) -> (String, String?) {
        guard let own = s.own else { return s.isCancelled ? ("Gestrichen", "xmark") : ("Laut Schichtplan", nil) }
        if let sick = s.sick { return ("Krank ab \(Dates.time(sick.from))", "cross.case.fill") }
        if own.isSick { return ("Krank", "cross.case.fill") }
        switch own.kind {
        case .off: return ("Frei", "sun.max.fill")
        case .changed: return ("Von dir geändert", "pencil")
        case .added: return ("Von dir eingetragen", "pencil")
        }
    }

    private func time(_ s: Shift, muted: Bool) -> some View {
        Text(Dates.timeRange(s.start, s.end))
            .font(.app(64, .bold, relativeTo: .largeTitle)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.3) // füllt die Breite, auch auf dem iPhone SE
            .strikethrough(s.isCancelled)
            .foregroundStyle(muted || s.isCancelled ? Theme.onDay.mix(with: Theme.day, by: 0.3) : Theme.onDay)
            // Schein in der Farbe des Grundes, damit sie sich vom Baum abhebt
            .shadow(color: Theme.day, radius: 2)
            .shadow(color: Theme.day, radius: 7)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(s.isCancelled ? "Entfällt: \(Dates.timeRange(s.start, s.end)) Uhr" : "\(Dates.timeRange(s.start, s.end)) Uhr")
    }

    private func stats(_ s: Shift, now: Date, motif: Shift.Motif?, season: BearSeason) -> some View {
        HStack(spacing: 8) {
            if !s.isCancelled {
                if now < s.start {
                    stat(Dates.countdown(s.start.timeIntervalSince(now)), "bis Beginn")
                } else if now < s.end {
                    stat(Dates.countdown(s.end.timeIntervalSince(now)), "bis Ende")
                } else {
                    stat("Vorbei", "Schicht")
                }
                stat(model.reminder.enabled ? Dates.time(s.start.addingTimeInterval(-Double(model.reminder.leadMinutes) * 60)) : "Aus", "Erinnerung")
            }
            stat(Dates.hoursDecimal(s.end.timeIntervalSince(s.start)), s.sick == nil ? "geplant" : "gearbeitet")
                .overlay(alignment: s.isCancelled ? .topTrailing : .top) {
                    if let motif {
                        ShiftBear(motif: motif, season: season, color: model.bearColor)
                    }
                }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.app(16, .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.app(12, relativeTo: .caption)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Theme.onDayBox)
        .padding(.vertical, 8).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.dayBox, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Rückfrage zum neuen Plan, anstelle der Kästchen
    @ViewBuilder
    private func conflict(_ s: Shift, own: Shift.Own) -> some View {
        if let c = s.conflict {
            HStack(spacing: 8) {
                Button("Plan nehmen") { model.change { try $0.removeOwnShift(own.id) } }
                    .foregroundStyle(Theme.onDayBox)
                    .frame(maxWidth: .infinity, minHeight: 46).background(Theme.dayBox, in: Capsule())
                Button("Meine behalten") { model.change { try $0.keepOwnShift(own.id, over: c) } }
                    .frame(maxWidth: .infinity, minHeight: 46).background(Theme.surface, in: Capsule())
            }
            .font(.app(15, .semibold))
            .buttonStyle(PressableCard())
        }
    }
}
