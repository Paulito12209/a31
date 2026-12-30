import A31Core
import SwiftUI

/// Schicht selbst eintragen, ändern, als frei oder krank markieren.
struct ShiftEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var day: DayKey
    @State private var slot = Slot(start: "06:00", end: "14:00")
    @State private var note = ""
    @State private var ownTime = false
    @State private var saveAsTemplate = false
    @State private var templateName = ""
    @State private var askSick = false
    @State private var sickPart = false
    @State private var sickTime = "12:00"
    @State private var error: String?
    /// nach dem Speichern: diesen Tag auf der Startseite zeigen
    private let onSaved: (DayKey) -> Void

    init(day: DayKey, onSaved: @escaping (DayKey) -> Void) {
        _day = State(initialValue: day)
        self.onSaved = onSaved
    }

    private var existing: Shift? { model.shift(on: day) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.gap) {
                    dayRow
                    if existing?.isCancelled != true { times }
                    if existing != nil { absence }
                    if let error { ErrorText(text: error) }
                }
                .padding(Theme.screenPadding)
            }
            .scrollIndicators(.never)
            .scrollDismissesKeyboard(.interactively)
            .sheetTitle(existing == nil ? "Schicht eintragen" : "Schicht ändern") { dismiss() }
            .bottomBar {
                if askSick {
                    Button("Krank speichern", action: saveSick).buttonStyle(PrimaryButton())
                } else if existing?.isCancelled != true {
                    Button("Speichern", action: save).buttonStyle(PrimaryButton())
                }
            }
        }
        .hostsActionPanel()
        .onAppear(perform: load)
        .onChange(of: day) { load() }
    }

    private func load() {
        askSick = false
        error = nil
        if let s = existing {
            slot = Slot(start: Dates.time(s.start), end: Dates.time(s.fullEnd))
            note = s.note ?? ""
            sickPart = s.sick != nil
            sickTime = suggestedSickTime(s)
            ownTime = !model.templates.contains { $0.slot == slot }
        } else {
            note = ""
            if let first = model.templates.first { slot = first.slot }
            ownTime = model.templates.isEmpty
        }
    }

    // MARK: Teile

    private var dayRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(stripDays, id: \.self) { d in
                        Button { day = d } label: {
                            VStack(spacing: 2) {
                                Text(Dates.weekdayShort[Dates.weekday(d)]).font(.app(13, .medium, relativeTo: .caption))
                                Text("\(Dates.dayNumber(d)).").font(.app(18, .bold))
                                Circle().fill(model.shift(on: d) == nil ? .clear : Theme.sky).frame(width: 6, height: 6)
                            }
                            .foregroundStyle(d == day ? Theme.onPrimary : Theme.text)
                            .frame(width: 54, height: 72)
                            .background(d == day ? Theme.primary : Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                        }
                        .buttonStyle(PressableCard())
                        .accessibilityLabel(Dates.dayHeading(d))
                        .accessibilityAddTraits(d == day ? .isSelected : [])
                        .id(d)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onAppear { proxy.scrollTo(day, anchor: .center) }
        }
    }

    /// Zwei Wochen ab heute; liegt der gewählte Tag außerhalb, seine Woche.
    private var stripDays: [DayKey] {
        let distance = Dates.daysBetween(model.today, day)
        let start = (0..<14).contains(distance) ? model.today : Dates.monday(of: day)
        return (0..<14).map { Dates.addDays(start, $0) }
    }

    private var times: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Dates.dayHeading(day)).font(.app(18, .bold)).foregroundStyle(Theme.text)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(model.templates) { t in
                        Chip(title: t.title(among: model.templates), detail: t.slot.range, selected: !ownTime && t.slot == slot) {
                            withAnimation(.snappy) {
                                ownTime = false
                                slot = t.slot
                            }
                        }
                        .holdPanel(t.title(among: model.templates)) {
                            [PanelAction(title: "Vorlage löschen", icon: "trash", destructive: true) { model.change { try $0.deleteTemplate(t.id) } }]
                        }
                    }
                    Chip(title: "Andere Zeit", detail: "selbst einstellen", selected: ownTime) { withAnimation(.snappy) { ownTime = true } }
                }
            }
            .scrollIndicators(.hidden)
            // Bis an den Kartenrand blättern, aber nicht darüber hinaus
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .padding(.horizontal, -18)
            if ownTime {
                VStack(spacing: 0) {
                    TimeField(title: "Beginn", time: $slot.start)
                    Divider()
                    TimeField(title: "Ende", time: $slot.end)
                    Divider()
                    Toggle("Als Vorlage merken", isOn: $saveAsTemplate.animation(.snappy)).font(.app(16, .medium)).frame(minHeight: 52)
                    if saveAsTemplate {
                        TextField("Name, z. B. Früh", text: $templateName).font(.app(16)).frame(minHeight: 48)
                    }
                }
            }
            TextField("Hinweis (optional)", text: $note)
                .font(.app(16)).padding(.horizontal, 16).frame(minHeight: 50)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
        }
        .card()
    }

    @ViewBuilder
    private var absence: some View {
        VStack(alignment: .leading, spacing: 10) {
            if askSick {
                Text("Ich bin krank").font(.app(18, .bold)).foregroundStyle(Theme.text)
                SegmentPicker(title: "Zeitraum", selection: $sickPart, options: [(false, "Ganze Schicht"), (true, "Ab einer Uhrzeit")])
                if sickPart { TimeField(title: "Krank ab", time: $sickTime) }
                Text("Melde dich in der Filiale trotzdem selbst krank. Die App gibt nichts weiter.").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                Button("Doch nicht") { withAnimation(.snappy) { askSick = false } }.buttonStyle(SoftButton())
            } else {
                if let s = existing {
                    if s.own?.isSick != true {
                        Button { withAnimation(.snappy) { askSick = true } } label: { Label("Ich bin krank", systemImage: "cross.case") }.buttonStyle(SoftButton())
                    }
                    if s.own == nil || s.own?.kind == .changed {
                        Button(action: saveOff) { Label("Ich habe frei", systemImage: "sun.max") }.buttonStyle(SoftButton())
                    }
                    if let own = s.own {
                        Button {
                            finish { try $0.removeOwnShift(own.id) }
                        } label: {
                            Label(own.kind == .added ? "Eintrag löschen" : "Zurück zum Plan", systemImage: own.kind == .added ? "trash" : "arrow.uturn.backward")
                        }
                        .buttonStyle(SoftButton(color: Theme.danger))
                    }
                }
            }
        }
        .card()
    }

    // MARK: Speichern

    private func finish(_ body: (Store) throws -> Void) {
        guard model.change({ try body($0) }) != nil else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onSaved(day)
        dismiss()
        Task {
            // Beim ersten Mal nach Mitteilungen fragen, dann gleich planen
            if await ReminderCenter.shared.askIfNeeded() { model.refresh() }
        }
    }

    private func save() {
        let d = slot.dates(on: day)
        if let text = ShiftMerge.validate(start: d.start, end: d.end) {
            error = text
            return
        }
        if ownTime, saveAsTemplate, let text = ShiftTemplate.validate(label: templateName, slot: slot) {
            error = text
            return
        }
        let s = existing
        finish { store in
            if ownTime, saveAsTemplate { try store.saveTemplate(ShiftTemplate(id: Store.newId(), label: templateName, slot: slot)) }
            if let own = s?.own {
                // „Krank ab“ bleibt bestehen, solange die Uhrzeit noch in der Schicht liegt
                let sick = s?.sick.flatMap { $0.from > d.start && $0.from < d.end ? $0.from : nil }
                try store.saveOwnShift(OwnShift(id: own.id, kind: own.kind == .added ? .added : .changed, start: d.start, end: d.end, isSick: sick != nil, sickFrom: sick, note: note))
            } else if let s {
                guard s.start != d.start || s.end != d.end || (s.note ?? "") != note else { return }
                try store.saveOwnShift(OwnShift(id: Store.newId(), kind: .changed, start: d.start, end: d.end, note: note, base: .init(id: s.id, start: s.start, end: s.end)))
            } else {
                try store.saveOwnShift(OwnShift(id: Store.newId(), kind: .added, start: d.start, end: d.end, note: note))
            }
        }
    }

    private func saveOff() {
        guard let s = existing else { return }
        finish { store in
            try store.saveOwnShift(OwnShift(
                id: s.own?.id ?? Store.newId(), kind: .off, start: s.start, end: s.fullEnd, note: note,
                base: s.own == nil ? .init(id: s.id, start: s.start, end: s.end) : nil
            ))
        }
    }

    private func saveSick() {
        guard let s = existing else { return }
        var from: Date?
        if sickPart {
            // Nachtschicht: Uhrzeit nach Mitternacht gehört zum Folgetag
            var at = Dates.date(Dates.dayKey(s.start), sickTime)
            if at < s.start { at = Dates.date(Dates.addDays(Dates.dayKey(s.start), 1), sickTime) }
            if let text = ShiftMerge.validateSick(start: s.start, end: s.fullEnd, from: at) {
                error = text
                return
            }
            from = at
        }
        finish { try $0.markSick(s, from: from, note: note) }
    }

    /// Vorschlag: erfasster Feierabend, sonst jetzt, sonst die Mitte der Schicht. Auf 5 Minuten gerundet.
    private func suggestedSickTime(_ s: Shift) -> String {
        if let sick = s.sick { return Dates.time(sick.from) }
        let inside = { (d: Date) in d > s.start && d < s.fullEnd }
        let tracked = model.tracking.sessions.compactMap(\.end).last(where: inside)
        let middle = s.start.addingTimeInterval(s.fullEnd.timeIntervalSince(s.start) / 2)
        let at = tracked ?? (inside(Date()) ? Date() : middle)
        return Dates.time(Date(timeIntervalSince1970: (at.timeIntervalSince1970 / 300).rounded() * 300))
    }
}
