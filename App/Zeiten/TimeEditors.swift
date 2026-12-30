import A31Core
import SwiftUI

/// Ganze Schicht nachtragen: Tag, Beginn, Ende, Pause.
struct AddTimesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var slot = Slot(start: "06:00", end: "14:00")
    @State private var pause = 30
    @State private var error: String?

    private var day: DayKey { Dates.dayKey(date) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    DateField(title: "Tag", date: $date, range: ...Date())
                    Divider()
                    TimeField(title: "Beginn", time: $slot.start)
                    Divider()
                    TimeField(title: "Feierabend", time: $slot.end)
                    Divider()
                    StepField(value: $pause, range: 0...180, step: 5, spoken: pause == 0 ? "keine" : "\(pause) min") {
                        HStack {
                            Text("Pause").font(.app(16, .medium))
                            Spacer()
                            Text(pause == 0 ? "keine" : "\(pause) min").font(.app(16, .bold)).monospacedDigit()
                        }
                    }
                    .frame(minHeight: 52)
                    if let error { ErrorText(text: error).padding(.top, 10) }
                }
                .foregroundStyle(Theme.text)
                .card()
                .padding(Theme.screenPadding)
            }
            .scrollIndicators(.never)
            .sheetTitle("Zeit nachtragen") { dismiss() }
            .bottomBar { Button("Speichern", action: save).buttonStyle(PrimaryButton()) }
        }
        .onAppear(perform: suggest)
        .onChange(of: day) { suggest() }
    }

    /// Geplante Schicht des Tages vorschlagen.
    private func suggest() {
        if let s = model.shift(on: day), !s.isCancelled { slot = Slot(start: Dates.time(s.start), end: Dates.time(s.end)) }
    }

    private func save() {
        let d = slot.dates(on: day)
        let length = d.end.timeIntervalSince(d.start)
        if let text = ShiftMerge.validate(start: d.start, end: d.end) { error = text; return }
        if d.end > Date() { error = "Das Ende liegt in der Zukunft."; return }
        if Double(pause) * 60 >= length { error = "Die Pause ist länger als die Schicht."; return }
        if model.tracking.sessions.contains(where: { $0.start < d.end && ($0.end ?? .distantFuture) > d.start }) {
            error = "Für diese Zeit gibt es schon einen Eintrag. Tippe ihn in der Liste an, um ihn zu ändern."
            return
        }
        let shift = model.shift(on: day)?.id
        func event(_ t: TimeEventType, _ at: Date) -> TimeEvent { TimeEvent(id: Store.newId(), type: t, at: at, source: "manual", shiftId: shift) }
        var events = [event(.shiftStart, d.start), event(.shiftEnd, d.end)]
        if pause > 0 {
            // Nur die Dauer ist bekannt: Pause auf ganze Minuten in die Mitte legen
            let begin = d.start.addingTimeInterval(((length - Double(pause) * 60) / 120).rounded() * 60)
            events += [event(.breakStart, begin), event(.breakEnd, begin.addingTimeInterval(Double(pause) * 60))]
        }
        if model.change({ try $0.add(events) }) != nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}

/// Einzelne Einträge einer Schicht korrigieren, ergänzen oder löschen.
struct SessionEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let sessionId: String

    /// Kennungen ändern sich bei Korrekturen, deshalb merken wir uns den Tag und den Beginn.
    @State private var start: Date?
    @State private var times: [String: String] = [:]
    @State private var error: String?
    @State private var adding: TimeEventType?
    @State private var newTime = "12:00"

    private var session: WorkSession? {
        model.tracking.sessions.first { $0.id == sessionId } ?? model.tracking.sessions.first { $0.start == start }
    }

    private var events: [TimeEvent] {
        let ids = Set(session?.eventIds ?? [])
        return TrackingState.effective(model.events).filter { ids.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let session {
                    VStack(spacing: Theme.gap) {
                        VStack(spacing: 0) {
                            ForEach(events) { e in
                                HStack(spacing: 4) {
                                    TimeField(title: e.type.label, time: Binding(get: { times[e.id] ?? Dates.time(e.at) }, set: { times[e.id] = $0 }), step: 1)
                                    if e.type == .breakStart || e.type == .breakEnd || (e.type == .shiftEnd && session.id == model.tracking.sessions.last?.id) {
                                        Button { remove(e, in: session) } label: { Image(systemName: "minus.circle").font(.title3).foregroundStyle(Theme.danger).frame(width: 44, height: 52) }
                                            .accessibilityLabel(e.type == .shiftEnd ? "Feierabend entfernen" : "Pause entfernen")
                                    }
                                }
                                if e.id != events.last?.id { Divider() }
                            }
                        }
                        .card()
                        extra(session)
                        if let error { ErrorText(text: error) }
                        AskButton(title: "Ganze Schicht löschen", question: PanelQuestion(title: "Schicht löschen?", text: "Die erfassten Zeiten dieser Schicht werden gelöscht.", run: delete))
                    }
                    .padding(Theme.screenPadding)
                }
            }
            .scrollIndicators(.never)
            .sheetTitle(session.map { Dates.dayHeading(Dates.dayKey($0.start)) } ?? "Zeiten") { dismiss() }
            .bottomBar { Button("Speichern", action: save).buttonStyle(PrimaryButton()) }
        }
        .onAppear { start = session?.start }
        .hostsActionPanel()
    }

    private func delete() {
        let ids = events.map(\.id)
        model.change { s in for id in ids { try s.deleteEvent(id) } }
        dismiss()
    }

    @ViewBuilder
    private func extra(_ s: WorkSession) -> some View {
        VStack(spacing: 10) {
            if adding != nil {
                TimeField(title: adding == .shiftEnd ? "Feierabend um" : "Pause ab", time: $newTime, step: 1)
                if adding == .breakStart { Text("Es werden 30 Minuten eingetragen. Das Ende kannst du danach ändern.").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted) }
                Button("Übernehmen") { addNew(s) }.buttonStyle(SoftButton())
            } else {
                if s.end != nil || model.tracking.status == .working {
                    Button { prepare(.breakStart, s) } label: { Label("Pause ergänzen", systemImage: "cup.and.saucer") }.buttonStyle(SoftButton())
                }
                if s.end == nil {
                    Button { prepare(.shiftEnd, s) } label: { Label("Feierabend nachtragen", systemImage: "flag.checkered") }.buttonStyle(SoftButton())
                }
            }
        }
    }

    private func prepare(_ type: TimeEventType, _ s: WorkSession) {
        let planned = model.shift(on: Dates.dayKey(s.start))?.end
        let guess = type == .shiftEnd ? (planned.map { min($0, Date()) } ?? Date()) : s.start.addingTimeInterval((s.end ?? Date()).timeIntervalSince(s.start) / 2)
        newTime = Dates.time(max(guess, s.start))
        withAnimation(.snappy) { adding = type }
    }

    /// Uhrzeit zum passenden Tag: Nachtschichten gehen über Mitternacht.
    private func resolve(_ time: String, after s: Date) -> Date {
        let day = Dates.dayKey(s)
        let at = Dates.date(day, time)
        return at.timeIntervalSince(s) < -59 ? Dates.date(Dates.addDays(day, 1), time) : at
    }

    private func addNew(_ s: WorkSession) {
        guard let type = adding else { return }
        let at = resolve(newTime, after: s.start)
        guard at > s.start, at <= (s.end ?? Date()) else {
            error = type == .shiftEnd ? "Der Feierabend muss zwischen Beginn und jetzt liegen." : "Die Pause muss in der Schicht liegen."
            return
        }
        var new = [TimeEvent(id: Store.newId(), type: type, at: at, source: "manual")]
        if type == .breakStart {
            let end = at.addingTimeInterval(30 * 60)
            guard end <= (s.end ?? Date()), !s.breaks.contains(where: { $0.start < end && ($0.end ?? .distantFuture) > at }) else {
                error = "Hier ist kein Platz für 30 Minuten Pause."
                return
            }
            new.append(TimeEvent(id: Store.newId(), type: .breakEnd, at: end, source: "manual"))
        } else if model.tracking.status == .onBreak, let since = model.tracking.breakSince, at < since {
            error = "Der Feierabend muss nach dem Beginn der Pause liegen."
            return
        }
        error = nil
        if check(new) { model.change { try $0.add(new) } }
        withAnimation(.snappy) { adding = nil }
    }

    /// Pausen immer paarweise entfernen, sonst bliebe eine halbe übrig.
    private func remove(_ e: TimeEvent, in s: WorkSession) {
        var ids = [e.id]
        if let i = events.firstIndex(where: { $0.id == e.id }) {
            if e.type == .breakStart, i + 1 < events.count, events[i + 1].type == .breakEnd { ids.append(events[i + 1].id) }
            if e.type == .breakEnd, i > 0, events[i - 1].type == .breakStart { ids.append(events[i - 1].id) }
        }
        withAnimation(.snappy) { _ = model.change { store in for id in ids { try store.deleteEvent(id) } } }
    }

    /// Passt die neue Reihenfolge noch zusammen, ohne dass ein Eintrag verloren geht?
    private func check(_ new: [TimeEvent]) -> Bool {
        let after = TrackingState(events: model.events + new)
        if after.ignoredEventIds.count > model.tracking.ignoredEventIds.count || after.sessions.count < model.tracking.sessions.count {
            error = "Die Reihenfolge passt nicht: Beginn, Pause, Feierabend. Bitte prüfe die Uhrzeiten."
            return false
        }
        return true
    }

    private func save() {
        guard let session else { return dismiss() }
        var anchor = session.start
        var new: [TimeEvent] = []
        for e in events {
            guard let time = times[e.id], time != Dates.time(e.at) else { continue }
            let at = e.type == .shiftStart ? Dates.date(Dates.dayKey(e.at), time) : resolve(time, after: anchor)
            if e.type == .shiftStart { anchor = at }
            if at > Date() {
                error = "„\(e.type.label)“ liegt in der Zukunft."
                return
            }
            new.append(TimeEvent(id: Store.newId(), type: e.type, at: at, source: "manual", shiftId: e.shiftId, replacesId: e.id))
        }
        if new.isEmpty { return dismiss() }
        guard check(new) else { return }
        if model.change({ try $0.add(new) }) != nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PrivacyList().sheetTitle("Was heißt „Privat“?", onDone: { dismiss() })
        }
        .presentationDetents([.large])
    }
}

/// Inhalt zum Datenschutz, als eigenes Blatt und als Unterseite der Einstellungen.
struct PrivacyList: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                item("iphone", "Alles liegt auf diesem iPhone", "Schichten, Zeiten, Logbuch und Fotos. Es gibt kein Konto und keinen eigenen Server.")
                item("cloud.sun", "Internet nur für das Wetter", "Ausgeschaltet, bis du es in den Einstellungen einschaltest. Dann fragt A31 höchstens einmal pro Stunde bei Apple nach dem Wetter, mit deinem ungefähren Standort. Er wird nicht gespeichert, und sonst wird nichts gesendet.")
                item("text.viewfinder", "Scannen ohne Internet", "Der Schichtplan wird auf dem iPhone gelesen. Aus dem Foto übernimmt die App nur deine Zeile. Hebst du das Foto auf, sind alle Namen außer deinem verdeckt. Einblenden geht nur mit Face ID oder Code. Das Foto bleibt auf diesem iPhone.")
                item("square.and.arrow.up", "Du entscheidest, was rausgeht", "Nur wenn du selbst etwas teilst, verlässt es das iPhone. Eine Übertragungsdatei enthält alles und ist nicht verschlüsselt. Sende sie nur an dich.")
                item("icloud", "iPhone-Backup", "Sicherst du dein iPhone in iCloud oder am Computer, sind die Daten der App wie bei anderen Apps dabei.")
                item("trash", "App nicht einfach löschen", "Mit der App verschwinden auch deine Daten. Zieh sie vorher auf ein neues iPhone um.")
                item("info.circle", "Keine offizielle Zeiterfassung", "Deine Zeiten hier sind private Notizen.")
            }
            .padding(Theme.screenPadding)
        }
        .scrollIndicators(.never)
        .background(Theme.background.ignoresSafeArea())
    }

    private func item(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.text).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.app(17, .bold)).foregroundStyle(Theme.text)
                Text(text).font(.app(15)).foregroundStyle(Theme.muted)
            }
        }
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }
}
