import A31Core
import SwiftUI
import UserNotifications

// Zeilen, die es in den Einstellungen und beim ersten Start gibt. Gehören in einen Abschnitt einer `Form`.

/// Mitteilung und Wecker vor jeder Schicht, beide mit eigener Zeit.
struct ReminderRows: View {
    @Binding var setting: ReminderSetting
    @Environment(\.scenePhase) private var phase
    @State private var denied = false
    @State private var alarmDenied = false
    @State private var asking = false

    var body: some View {
        Toggle(isOn: $setting.enabled.animation()) { RowLabel("Mitteilung", "Erinnert dich vor jeder Schicht") }
            .listRowSeparator(setting.enabled ? .hidden : .automatic, edges: .bottom)
            .task(id: phase) { await check() }
        if setting.enabled {
            LeadRows(minutes: $setting.leadMinutes, presets: [(60, "1 Stunde"), (120, "2 Stunden")])
            NavigationLink { UrgentReminderView(on: $setting.asAlarm) } label: {
                HStack {
                    Text("Bei „Nicht stören“")
                    Spacer(minLength: 12)
                    Text(setting.asAlarm ? "Ein" : "Aus").foregroundStyle(Theme.muted)
                }
            }
            if denied {
                PermissionHint(title: "A31 darf noch keine Mitteilungen schicken", detail: "Tippe auf „Öffnen“ und erlaube die Mitteilungen.", url: UIApplication.openNotificationSettingsURLString)
            }
        }
        if AlarmCenter.isSupported {
            Toggle(isOn: Binding(get: { setting.wakes }, set: setWakes)) { RowLabel("Wecker", "Klingelt auch, wenn das iPhone stumm ist") }
                .disabled(asking)
                .listRowSeparator(setting.wakes ? .hidden : .automatic, edges: .bottom)
            if setting.wakes {
                LeadRows(minutes: $setting.wakeLeadMinutes, presets: [(60, "1 Stunde"), (90, "1,5 Stunden"), (120, "2 Stunden")])
            }
            if alarmDenied {
                PermissionHint(title: "A31 darf noch keinen Wecker stellen", detail: "Tippe auf „Öffnen“ und schalte dort „Wecker“ ein.", url: UIApplication.openSettingsURLString)
            }
        } else {
            RowLabel("Wecker", "Gibt es ab iOS 26").foregroundStyle(Theme.muted)
        }
    }

    private func check() async {
        denied = await ReminderCenter.shared.status() == .denied
        let stillDenied = AlarmCenter.shared.isDenied
        // Zurück aus den iOS-Einstellungen und jetzt erlaubt: Der Wecker war gewollt, also gleich einschalten
        if alarmDenied, !stillDenied, await AlarmCenter.shared.askIfNeeded() { withAnimation { setting.wakes = true } }
        withAnimation { alarmDenied = (alarmDenied || setting.wakes) && stillDenied }
    }

    /// iOS fragt beim ersten Einschalten um Erlaubnis. Ohne sie bleibt der Schalter aus.
    private func setWakes(_ on: Bool) {
        guard on else {
            withAnimation {
                setting.wakes = false
                alarmDenied = false
            }
            return
        }
        asking = true
        Task {
            let allowed = await AlarmCenter.shared.askIfNeeded()
            withAnimation {
                setting.wakes = allowed
                alarmDenied = !allowed
            }
            asking = false
        }
    }
}

/// Zeile mit Erklärung darunter
struct RowLabel: View {
    let title: String
    let detail: String

    init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(detail).font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
        }
    }
}

/// Fehlt eine Erlaubnis: erklärt sie und führt direkt zur Seite von A31 in den iOS-Einstellungen.
struct PermissionHint: View {
    @Environment(\.openURL) private var openURL
    let title: String
    let detail: String
    let url: String

    var body: some View {
        Button { if let url = URL(string: url) { openURL(url) } } label: {
            HStack(spacing: 12) {
                RowLabel(title, detail).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("Öffnen").font(.app(15, .medium)).foregroundStyle(Theme.onPrimary)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Theme.primary, in: .capsule)
            }
        }
        .accessibilityHint("Öffnet die iOS-Einstellungen")
    }
}

/// „Wie lange vorher?“ mit Vorschlägen und eigener Zeit. Gehört zum Schalter darüber.
private struct LeadRows: View {
    @Binding var minutes: Int
    let presets: [(value: Int, label: String)]
    /// „Andere Zeit“ gewählt, auch wenn der Wert gerade einem Vorschlag entspricht
    @State private var own = false

    private var custom: Bool { own || !presets.contains { $0.value == minutes } }

    var body: some View {
        MenuRow(title: "Wie lange vorher?", selection: Binding(get: { custom ? 0 : minutes }, set: { new in
            withAnimation { own = new == 0 }
            if new > 0 { minutes = new }
        }), options: presets + [(0, "Andere Zeit")])
            .listRowSeparator(.hidden, edges: .top)
        if custom {
            StepField(value: Binding(get: { minutes }, set: { own = true; minutes = $0 }), range: Reminders.leadRange, step: 5, spoken: text) { Text(text) }
        }
    }

    private var text: String {
        let h = minutes / 60
        let m = minutes % 60
        return h == 0 ? "\(m) Minuten vorher" : m == 0 ? "\(h) h vorher" : "\(h) h \(m) min vorher"
    }
}

/// Maskottchen und Namen in der Leiste ein- und ausblenden. Die Farbe wählt man in `bearPanel`.
struct LookRows: View {
    @Environment(AppModel.self) private var model
    @Binding var choosingBear: Bool

    var body: some View {
        Toggle("Maskottchen anzeigen", isOn: Binding(
            get: { model.showsMascot },
            set: { on in withAnimation { _ = model.change { try $0.setShowsMascot(on) } } }
        ))
        .listRowSeparator(model.showsMascot ? .hidden : .automatic, edges: .bottom)
        if model.showsMascot {
            SwatchRow(title: "Bärenfarbe", current: model.bearColor.swatch) { choosingBear = true }
                .listRowSeparator(.hidden, edges: .top) // gehört zum Schalter darüber
        }
        Toggle("Namen in der Leiste", isOn: Binding(
            get: { model.showsTabNames },
            set: { on in withAnimation(.snappy) { _ = model.change { try $0.setShowsTabNames(on) } } }
        ))
        NavigationLink { WeatherSettingsView() } label: {
            HStack {
                Text("Wetter auf der Startseite")
                Spacer(minLength: 12)
                Text(model.showsWeather ? "Ein" : "Aus").foregroundStyle(Theme.muted)
            }
        }
    }
}

extension View {
    func bearPanel(isPresented: Binding<Bool>) -> some View { modifier(BearPanel(isPresented: isPresented)) }
}

private struct BearPanel: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.bottomPanel("Bärenfarbe", isPresented: $isPresented) {
            SwatchGrid(selection: Binding(
                get: { model.bearColor },
                set: { color in model.change { try $0.setBearColor(color) } }
            ), options: BearColor.allCases.map(\.swatch))
        }
    }
}

/// Unterseite: Erinnerung trotz „Nicht stören“, mit allem, was man dazu wissen sollte.
private struct UrgentReminderView: View {
    @Binding var on: Bool

    var body: some View {
        Form {
            Section {
                Toggle("Trotzdem erinnern", isOn: $on)
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Die Erinnerung kommt als dringende Mitteilung, auch wenn „Nicht stören“ an ist.")
                    Text("Ist das iPhone stumm, bleibt sie stumm." + (AlarmCenter.isSupported ? " Soll es klingeln, schalte den Wecker ein." : " Einen Wecker ersetzt sie nicht."))
                    Text("Erinnerungen reichen 14 Tage voraus. Öffne A31 ab und zu, damit neue Schichten dazukommen.")
                }
                .font(.app(15)).foregroundStyle(Theme.muted).padding(.top, 6)
            }
            .themedRows()
        }
        .scrollIndicators(.never)
        .font(.app(16))
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Bei „Nicht stören“")
        .navigationBarTitleDisplayMode(.inline)
    }
}
