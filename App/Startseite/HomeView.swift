import A31Core
import SwiftUI

struct HomeView: View {
    enum Sheet: Identifiable {
        case settings, scan, guide
        case shift(DayKey)
        var id: String {
            switch self {
            case .settings: return "settings"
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
    @State private var confirmStart = false

    private var focus: DayKey { day ?? model.today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header.padding(.horizontal, Theme.screenPadding)
                    WeekStrip(day: $day)
                    DayPager(day: $day, edit: { sheet = .shift($0) })
                    nowSection.padding(.horizontal, Theme.screenPadding)
                    Text("Nur auf diesem iPhone · offizieller Plan bleibt maßgeblich")
                        .font(.app(12, relativeTo: .caption)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        .padding(.horizontal, Theme.screenPadding)
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { backToToday }
            .tabScreen(.home, atTop: goToday)
            .ownHeader()
        }
        .onChange(of: model.today) { old, new in if day == old { day = new } } // über Mitternacht offen
        .sheet(item: $sheet) { s in
            switch s {
            case .settings: SettingsView()
            case .scan: ScanView { monday in goTo(weekOf: monday) }
            case .guide: GuideView()
            case .shift(let d): ShiftEditor(day: d) { day = $0 }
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

    // MARK: Kopf

    /// Begrüßung und Zahnrad auf einer Höhe, darunter die Woche.
    private var header: some View {
        let monday = Dates.monday(of: focus)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(greeting).font(.app(26, .bold, relativeTo: .title)).lineLimit(2).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { sheet = .settings } label: { Image(systemName: "gearshape").font(.system(size: 22, weight: .medium)).frame(width: 44, height: 44) }
                    .accessibilityLabel("Einstellungen")
            }
            .foregroundStyle(Theme.text)
            Text(Dates.weekRelativeLabel(Dates.daysBetween(Dates.monday(of: model.today), monday) / 7, week: Dates.isoWeek(monday)))
                .font(.app(13, .medium, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                .contentTransition(.opacity)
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
        .trackingConfirmation(.startShift, isPresented: $confirmStart) { bar.select(.times) }
    }

    /// Nur wenn heute gearbeitet wird oder die Zeit schon läuft.
    @ViewBuilder
    private var trackingRow: some View {
        let state = model.tracking
        if state.status != .free || model.shift(on: model.today).map({ !$0.isCancelled }) ?? false {
            Button {
                if state.status == .free { confirmStart = true } else { bar.select(.times) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: state.status == .free ? "play.fill" : "clock.fill").font(.system(size: 17, weight: .semibold))
                    Text(state.status == .free ? "Schicht starten" : state.status == .onBreak ? "Pause läuft" : "Arbeit läuft")
                    if let since = state.breakSince ?? state.since { Text("seit \(Dates.time(since))").fontWeight(.regular).opacity(0.8) }
                }
            }
            .buttonStyle(PrimaryButton())
        }
    }

    private var scanTile: some View {
        Button { sheet = .scan } label: {
            VStack(alignment: .leading, spacing: 2) {
                Image(systemName: "camera").font(.system(size: 21, weight: .semibold))
                    .frame(width: 52, height: 52).background(Theme.surface, in: Circle())
                Spacer(minLength: 24)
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
        }
        .buttonStyle(PressableCard())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan scannen, deine Schichten übernehmen")
        .accessibilityAddTraits(.isButton)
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
            arrow("chevron.left", "Vorige Woche", -7)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(weeks, id: \.self) { monday in
                        HStack(spacing: 6) {
                            ForEach(Dates.week(of: monday), id: \.self) { cell($0) }
                        }
                        .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $week)
            .scrollIndicators(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            arrow("chevron.right", "Nächste Woche", 7)
        }
        .onChange(of: day) { _, new in
            guard let new, Dates.monday(of: new) != week else { return }
            withAnimation(.smooth) { week = Dates.monday(of: new) }
        }
        .onChange(of: week) { _, new in
            // Von Hand geblättert: derselbe Wochentag in der neuen Woche
            guard let new, let day, Dates.monday(of: day) != new else { return }
            self.day = clamp(Dates.addDays(new, Dates.weekday(day)))
        }
    }

    private func clamp(_ d: DayKey) -> DayKey {
        min(max(d, Dates.addDays(model.today, -AppModel.reach)), Dates.addDays(model.today, AppModel.reach))
    }

    private func arrow(_ icon: String, _ label: String, _ delta: Int) -> some View {
        Button {
            withAnimation(.smooth) { day = clamp(Dates.addDays(day ?? model.today, delta)) }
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

/// Die große Karte, seitlich von Tag zu Tag wischbar.
struct DayPager: View {
    @Environment(AppModel.self) private var model
    @Binding var day: DayKey?
    let edit: (DayKey) -> Void

    private var days: [DayKey] { (-AppModel.reach...AppModel.reach).map { Dates.addDays(model.today, $0) } }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(days, id: \.self) { d in
                    HeroCard(day: d, edit: edit)
                        .padding(.horizontal, Theme.screenPadding)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $day)
        .scrollIndicators(.hidden)
        .frame(height: height)
        .sensoryFeedback(.selection, trigger: day)
    }

    /// Feste Höhe für alle Tage, damit beim Wischen nichts springt. Wächst mit der Schriftgröße.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 252
}

private struct HeroCard: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    let edit: (DayKey) -> Void

    var body: some View {
        let isToday = day == model.today
        let own = model.shift(on: day)
        // Heute frei: die Karte zeigt gleich die nächste Schicht
        let shift = own ?? (isToday ? model.nextShift(after: Date()) : nil)
        let shiftDay = shift.map { Dates.dayKey($0.start) } ?? day
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                if !isToday {
                    SerifHeading(before: "Schicht ", serif: "am Tag", size: 30)
                } else {
                    SerifHeading(before: own == nil ? "Nächste " : "Heute ", serif: "Schicht", size: 30)
                }
                if !isToday || (own == nil && shift != nil) {
                    Text(shiftDay == Dates.addDays(model.today, 1) ? "Morgen" : Dates.dayHeading(shiftDay)).font(.app(15, .medium))
                }
            }
            .padding(.trailing, shift == nil ? 0 : 46)
            if let shift {
                VStack(alignment: .leading, spacing: 2) { details(shift) }
            } else {
                Text(isToday ? "Keine Schicht geplant" : "Frei").font(.app(38, .bold, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                Button { edit(day) } label: {
                    Label("Schicht eintragen", systemImage: "plus")
                        .font(.app(15, .semibold)).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Theme.heroStat, in: Capsule())
                }
                .buttonStyle(PressableCard())
            }
        }
        .foregroundStyle(Theme.onHero)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if shift != nil {
                Button { edit(shiftDay) } label: {
                    Image(systemName: "pencil").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text)
                        .frame(width: 46, height: 46).background(Theme.heroStat, in: Circle())
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
                }
                .accessibilityLabel("Schicht ändern")
                .padding(12)
            }
        }
        .deco(150, Theme.decoOnHero, x: 40, y: -50)
        .background(Theme.hero)
        .clipShape(RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Schicht

    @ViewBuilder
    private func details(_ s: Shift) -> some View {
        Text(Dates.timeRange(s.start, s.end))
            .font(.app(38, .bold, relativeTo: .largeTitle)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.6)
            .strikethrough(s.isCancelled).opacity(s.isCancelled ? 0.6 : 1)
            .accessibilityLabel(s.isCancelled ? "Entfällt: \(Dates.timeRange(s.start, s.end)) Uhr" : "\(Dates.timeRange(s.start, s.end)) Uhr")
        HStack(spacing: 6) {
            if let badge = badge(s) { Badge(text: badge.0, icon: badge.1) }
            if let note = s.note, !note.isEmpty { Text(note).font(.app(14)).lineLimit(1).opacity(0.85) }
        }
        .frame(minHeight: 26)
        Spacer(minLength: 0)
        if let c = s.conflict, let own = s.own {
            conflict(c, own: own)
        } else {
            TimelineView(.everyMinute) { t in stats(s, now: t.date) }
        }
    }

    private func badge(_ s: Shift) -> (String, String)? {
        guard let own = s.own else { return s.isCancelled ? ("Gestrichen", "xmark") : nil }
        if let sick = s.sick { return ("Krank ab \(Dates.time(sick.from))", "cross.case.fill") }
        if own.isSick { return ("Krank", "cross.case.fill") }
        switch own.kind {
        case .off: return ("Frei", "sun.max.fill")
        case .changed: return ("Von dir geändert", "pencil")
        case .added: return ("Von dir eingetragen", "pencil")
        }
    }

    private func stats(_ s: Shift, now: Date) -> some View {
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
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.app(18, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.app(13, relativeTo: .caption)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Theme.text)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroStat, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func conflict(_ c: Shift.Conflict, own: Shift.Own) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(c.cancelled ? "Im neuen Plan gestrichen." : "Neuer Plan: \(Dates.timeRange(c.start, c.end))").font(.app(15, .medium))
            HStack(spacing: 8) {
                Button("Plan nehmen") { model.change { try $0.removeOwnShift(own.id) } }
                    .foregroundStyle(Color(red: 0.07, green: 0.106, blue: 0.36))
                    .frame(maxWidth: .infinity, minHeight: 46).background(.white, in: Capsule())
                Button("Meine behalten") { model.change { try $0.keepOwnShift(own.id, over: c) } }
                    .frame(maxWidth: .infinity, minHeight: 46).background(Theme.heroTile, in: Capsule())
            }
            .font(.app(15, .semibold))
            .buttonStyle(PressableCard())
        }
    }
}
