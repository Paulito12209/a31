import A31Core
import SwiftUI

extension View {
    /// Vor jeder Zeiterfassung wird gefragt, damit ein versehentliches Tippen nichts speichert.
    func trackingConfirmation(_ action: TrackingAction, isPresented: Binding<Bool>) -> some View {
        modifier(TrackingConfirmation(action: action, isPresented: isPresented))
    }
}

private struct TrackingConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model
    let action: TrackingAction
    @Binding var isPresented: Bool

    private var texts: (title: String, message: String, confirm: String) {
        switch action {
        case .startShift: return ("Schicht starten?", "Deine Arbeitszeit wird ab jetzt erfasst.", "Starten")
        case .startBreak: return ("Pause starten?", "Die Pause beginnt jetzt.", "Pause starten")
        case .endBreak: return ("Pause beenden?", "Die Pause endet jetzt, die Arbeit läuft weiter.", "Pause beenden")
        case .endShift: return ("Feierabend?", "Deine Arbeitszeit wird jetzt beendet.", "Feierabend")
        }
    }

    /// Früher Feierabend: Rest der Schicht kann als krank gelten.
    private var early: Shift? {
        guard action == .endShift, let s = model.currentShift(at: Date()), Date() > s.start, s.end.timeIntervalSinceNow > 15 * 60 else { return nil }
        return s
    }

    func body(content: Content) -> some View {
        content.alert(texts.title, isPresented: $isPresented) {
            Button("Abbrechen", role: .cancel) {}
            if early != nil { Button("Krank nach Hause") { model.track(action, sick: true) } }
            Button(texts.confirm) { model.track(action) }
        } message: {
            Text(texts.message + " (\(Dates.time(Date())) Uhr)" + (early.map { "\nGehst du krank nach Hause, gilt der Rest der Schicht bis \(Dates.time($0.end)) als krank." } ?? ""))
        }
    }
}

struct TimesView: View {
    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @State private var asking: TrackingAction?
    @State private var lastAsked = TrackingAction.startShift
    @State private var adding = false
    @State private var privacy = false
    @State private var editing: SessionRef?
    @State private var scrolled = false
    @State private var pull = PullProgress()
    /// Höhe bis zum unteren Bildschirmrand, damit der Privat-Hinweis erst beim Scrollen auftaucht
    @State private var screenful: CGFloat = 0

    struct SessionRef: Identifiable { let id: String }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.gap) {
                    VStack(spacing: Theme.gap) {
                        PageHeader(before: "Zei", serif: "ten", actionLabel: "Zeiten nachtragen", compact: scrolled, line: scrolled, back: bar.layout.contains(.times) ? nil : { bar.back() }, action: { adding = true })
                        status
                        week
                        history
                    }
                    .frame(minHeight: screenful, alignment: .top)
                    .zIndex(1) // Kopfzeile bleibt über dem Hinweis
                    privacyNote
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, PageHeader.top)
                .padding(.bottom, 28)
                .pullDamped()
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, new in scrolled = new }
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height + $0.contentInsets.bottom } action: { _, new in screenful = new }
            .tabScreen(.times)
            .pullsSettings(pull)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .background(Theme.background.ignoresSafeArea())
        }
        .trackingConfirmation(lastAsked, isPresented: $asking.isSet())
        .sheet(isPresented: $adding) { AddTimesView() }
        .sheet(isPresented: $privacy) { PrivacyView() }
        .sheet(item: $editing) { SessionEditor(sessionId: $0.id) }
    }

    private func ask(_ a: TrackingAction) {
        lastAsked = a
        asking = a
    }

    /// Nur ein Hinweis ganz unten; Antippen erklärt mehr.
    private var privacyNote: some View {
        Button { privacy = true } label: {
            Label("Privat: Deine Zeiten bleiben auf diesem iPhone.", systemImage: "lock")
                .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Erklärt, was auf dem iPhone bleibt")
    }

    // MARK: Laufende Schicht

    private var status: some View {
        TimelineView(.periodic(from: .now, by: model.tracking.status == .free ? 60 : 1)) { t in
            let state = model.tracking
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Circle().fill(state.status == .free ? Color.white.opacity(0.4) : state.status == .working ? Theme.sky : Color.orange).frame(width: 10, height: 10)
                    Text(state.status == .free ? "Nicht gestartet" : state.status == .working ? "Arbeit läuft" : "Pause läuft").font(.app(16, .medium))
                    Spacer()
                    if let since = state.breakSince ?? state.since { Text("seit \(Dates.time(since))").font(.app(15)).opacity(0.8) }
                }
                Text(clock(state, now: t.date))
                    .font(.app(54, .bold, relativeTo: .largeTitle)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .accessibilityLabel(state.status == .free ? "Keine Schicht läuft" : "\(Dates.hm(running(state, now: t.date))) Stunden")
                if let open = state.sessions.last, open.end == nil {
                    Text(state.status == .onBreak ? "Gearbeitet: \(Dates.hm(open.workDuration(t.date))) h" : open.breaks.isEmpty ? "Noch keine Pause" : "Pause bisher: \(Dates.hm(open.breakDuration(t.date))) h")
                        .font(.app(15)).opacity(0.85)
                }
                ForEach(Array(state.hints(t.date).enumerated()), id: \.offset) { _, hint in hintView(hint) }
                HStack(spacing: 10) {
                    ForEach(TrackingState.allowed(state.status)) { action in
                        Button(label(action)) { ask(action) }
                            .font(.app(17, .semibold))
                            .foregroundStyle(solid(action) ? Theme.navy : .white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(solid(action) ? Color.white : Theme.heroTile, in: Capsule())
                            .buttonStyle(PressableCard())
                    }
                }
            }
            .foregroundStyle(Theme.onHero)
            .card(Theme.hero, radius: Theme.heroRadius, padding: 22)
        }
    }

    private func solid(_ a: TrackingAction) -> Bool { a != .endShift }

    private func label(_ a: TrackingAction) -> String {
        switch a {
        case .startShift: return "Schicht starten"
        case .startBreak: return "Pause"
        case .endBreak: return "Weiter arbeiten"
        case .endShift: return "Feierabend"
        }
    }

    private func running(_ s: TrackingState, now: Date) -> TimeInterval {
        guard let open = s.sessions.last, open.end == nil else { return 0 }
        return s.status == .onBreak ? now.timeIntervalSince(s.breakSince ?? now) : open.workDuration(now)
    }

    private func clock(_ s: TrackingState, now: Date) -> String {
        guard s.status != .free else { return "0:00" }
        let sec = Int(max(0, running(s, now: now)))
        return String(format: "%d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60)
    }

    @ViewBuilder
    private func hintView(_ hint: TrackingHint) -> some View {
        switch hint {
        case .breakReminder(let worked):
            hintBox("Du arbeitest seit \(Dates.hm(worked)) h mit weniger als 30 Minuten Pause.", icon: "cup.and.saucer")
        case .longRunning(let total):
            Button {
                if let id = model.tracking.sessions.last?.id { editing = SessionRef(id: id) }
            } label: {
                hintBox("Läuft seit \(Dates.hm(total)) h. Feierabend vergessen? Hier nachtragen.", icon: "exclamationmark.circle")
            }
            .buttonStyle(PressableCard())
        }
    }

    private func hintBox(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.app(15, .medium)).foregroundStyle(Theme.onWarn).multilineTextAlignment(.leading)
            .card(Theme.warn, radius: Theme.tileRadius, padding: 12)
    }

    // MARK: Woche

    private var week: some View {
        TimelineView(.everyMinute) { t in
            let monday = Dates.monday(of: model.today)
            let from = Dates.startOfDay(monday)
            let to = Dates.startOfDay(Dates.addDays(monday, 7))
            let sum = model.tracking.summary(from: from, to: to, now: t.date)
            let planned = model.shifts.filter { !$0.isCancelled && $0.start >= from && $0.start < to }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            HStack(spacing: 10) {
                tile("\(Dates.hm(sum.worked)) h", "gearbeitet")
                tile("\(Dates.hm(sum.breaks)) h", "Pause")
                tile("\(Dates.hm(planned)) h", "geplant")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diese Woche")
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.app(18, .bold)).monospacedDigit().foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.app(13, relativeTo: .caption)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .card(radius: Theme.tileRadius, padding: 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Verlauf

    @ViewBuilder
    private var history: some View {
        if model.tracking.sessions.isEmpty {
            EmptyHint(icon: "clock", title: "Noch keine Zeiten", text: "Tippe auf „Schicht starten“, wenn du anfängst. Vergessene Zeiten trägst du mit ＋ nach.")
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(DateGroup.by(model.tracking.sessions.reversed()) { Dates.monday(of: Dates.dayKey($0.start)) }) { g in
                    HStack(alignment: .firstTextBaseline) {
                        Text(Dates.weekLabel(g.id)).font(.app(17, .bold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("\(Dates.hm(g.items.filter { $0.end != nil }.reduce(0) { $0 + $1.workDuration(Date()) })) h").font(.app(15, .medium)).monospacedDigit().foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 10)
                    ForEach(g.items) { row($0) }
                }
            }
        }
    }

    private func row(_ s: WorkSession) -> some View {
        Button { editing = SessionRef(id: s.id) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Dates.shortDay(Dates.dayKey(s.start))).font(.app(16, .semibold)).foregroundStyle(Theme.text)
                    Text(s.end.map { "\(Dates.time(s.start))–\(Dates.time($0))" } ?? "\(Dates.time(s.start)) · läuft")
                        .font(.app(15)).monospacedDigit().foregroundStyle(Theme.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(s.end == nil ? "läuft" : "\(Dates.hm(s.workDuration(Date()))) h").font(.app(17, .bold)).monospacedDigit().foregroundStyle(Theme.text)
                    if !s.breaks.isEmpty { Text("Pause \(Dates.hm(s.breakDuration(Date())))").font(.app(14, relativeTo: .footnote)).monospacedDigit().foregroundStyle(Theme.muted) }
                }
                if s.hasManualEvents { Image(systemName: "pencil").font(.footnote).foregroundStyle(Theme.muted).accessibilityLabel("Nachgetragen oder korrigiert") }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
            .card(radius: Theme.tileRadius, padding: 14)
        }
        .buttonStyle(PressableCard())
    }
}
