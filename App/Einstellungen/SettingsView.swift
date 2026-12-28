import A31Core
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    @State private var name = ""
    @State private var setting = ReminderSetting()
    @State private var loaded = false
    @State private var customLead = false
    @State private var denied = false
    @State private var privacy = false
    @State private var askErase = false
    @State private var lockBusy = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Vor- und Nachname", text: $name)
                            .textContentType(.name).autocorrectionDisabled().submitLabel(.done)
                            .onSubmit(saveName)
                    } header: { Text("Name im Schichtplan") } footer: { Text("Damit findet die App beim Scannen deine Zeile.") }

                    reminders

                    Section("Erscheinungsbild") {
                        BearColorPicker(selection: Binding(
                            get: { model.bearColor },
                            set: { color in model.change { try $0.setBearColor(color) } }
                        ))
                        SegmentPicker(title: "Erscheinungsbild", selection: $model.appearance, options: AppModel.Appearance.allCases.map { ($0, $0.label) })
                    }

                    Section {
                        Toggle("App sperren", isOn: Binding(get: { setting.appLock }, set: setLock)).disabled(lockBusy)
                    } header: { Text("Sicherheit") } footer: { Text("Öffnen nur mit Face ID, Touch ID oder deinem iPhone-Code.") }

                    Section {
                        NavigationLink { TransferView() } label: { Label("Auf ein anderes iPhone übertragen", systemImage: "iphone.and.arrow.forward") }
                        NavigationLink { ExportView() } label: { Label("Zeiten und Daten als Datei", systemImage: "doc.text") }
                        Button { privacy = true } label: { Label("Was heißt „Privat“?", systemImage: "lock") }
                    } header: { Text("Deine Daten") } footer: { Text("Alles liegt nur auf diesem iPhone. Löschst du die App, sind die Daten weg.") }

                    Section {
                        Button("Alle Daten löschen", role: .destructive) { askErase = true }
                    } footer: { Text("A31 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")\nPrivates Hilfsmittel, keine offizielle Arbeitszeiterfassung.") }
                }
                .themedRows()
            }
            .font(.app(16))
            .foregroundStyle(Theme.text)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .sheetTitle("Einstellungen", cancel: "Fertig") { dismiss() }
        }
        .onAppear(perform: load)
        .onDisappear(perform: saveName)
        .task(id: phase) { denied = await ReminderCenter.shared.status() == .denied }
        .onChange(of: setting) { old, new in
            guard loaded, old != new else { return }
            model.change { try $0.save(new) }
        }
        .sheet(isPresented: $privacy) { PrivacyView() }
        .alert("Alle Daten löschen?", isPresented: $askErase) {
            Button("Abbrechen", role: .cancel) {}
            Button("Endgültig löschen", role: .destructive) {
                loaded = false
                name = ""
                model.eraseAll()
                dismiss()
            }
        } message: {
            Text("Schichten, Zeiten, Logbuch und Fotos auf diesem iPhone werden gelöscht. Das lässt sich nicht rückgängig machen.")
        }
    }

    private var reminders: some View {
        Section {
            Toggle("An Schichten erinnern", isOn: $setting.enabled)
            if setting.enabled {
                Picker("Wie lange vorher?", selection: Binding(get: { customLead ? 0 : setting.leadMinutes }, set: { new in
                    withAnimation { customLead = new == 0 }
                    if new > 0 { setting.leadMinutes = new }
                })) {
                    Text("1 Stunde").tag(60)
                    Text("2 Stunden").tag(120)
                    Text("Andere Zeit").tag(0)
                }
                if customLead {
                    StepField(value: $setting.leadMinutes, range: Reminders.leadRange, step: 5, spoken: leadText) { Text(leadText) }
                }
                Toggle("Auch bei „Nicht stören“", isOn: $setting.asAlarm)
            }
            if denied {
                Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } } label: {
                    Label("Mitteilungen sind aus. In iOS einschalten", systemImage: "bell.slash")
                }
            }
        } header: { Text("Erinnerung") } footer: {
            Text(setting.asAlarm ? "Kommt als dringende Mitteilung. Ist das iPhone stumm, bleibt sie stumm. Ein Wecker ersetzt sie nicht." : "Gilt für die nächsten 14 Tage. Öffne die App ab und zu, damit neue Schichten dazukommen.")
        }
    }

    private var leadText: String {
        let h = setting.leadMinutes / 60
        let m = setting.leadMinutes % 60
        return h == 0 ? "\(m) Minuten vorher" : m == 0 ? "\(h) h vorher" : "\(h) h \(m) min vorher"
    }

    private func load() {
        guard !loaded else { return }
        name = model.name ?? ""
        setting = model.reminder
        customLead = ![60, 120].contains(setting.leadMinutes)
        loaded = true
    }

    private func saveName() {
        guard loaded, name.contains(where: \.isLetter), name != model.name else { return }
        model.change { try $0.setName(name) }
    }

    /// Ein- und Ausschalten nur nach erfolgreicher Prüfung, sonst sperrt man sich aus.
    private func setLock(_ on: Bool) {
        guard LockWindow.deviceHasPasscode else {
            model.problem = "Dafür braucht dein iPhone einen Code. Du legst ihn in den iOS-Einstellungen unter „Face ID & Code“ fest."
            return
        }
        lockBusy = true
        Task {
            if await LockWindow.ask(on ? "App-Sperre einschalten" : "App-Sperre ausschalten") {
                LockWindow.shared.unlock()
                setting.appLock = on
            }
            lockBusy = false
        }
    }
}
