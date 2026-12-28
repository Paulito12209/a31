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
                    } header: { title("Name im Schichtplan") }

                    reminders

                    Section {
                        MenuRow(title: "Bärenfarbe", selection: Binding(
                            get: { model.bearColor },
                            set: { color in model.change { try $0.setBearColor(color) } }
                        ), options: BearColor.allCases.map { ($0, $0.label) })
                        MenuRow(title: "Erscheinungsbild", selection: $model.appearance, options: AppModel.Appearance.allCases.map { ($0, $0.label) })
                    } header: { title("Aussehen") }

                    Section {
                        Toggle(isOn: Binding(get: { setting.appLock }, set: setLock)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("App sperren")
                                Text("Mit Face ID, Touch ID oder Code").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                            }
                        }
                        .disabled(lockBusy)
                    } header: { title("Sicherheit") }

                    Section {
                        NavigationLink("Auf neues iPhone umziehen") { TransferView() }
                        NavigationLink("Als Datei exportieren") { ExportView() }
                        NavigationLink("Datenschutz") {
                            PrivacyList().navigationTitle("Datenschutz").navigationBarTitleDisplayMode(.inline)
                        }
                    } header: { title("Deine Daten") }

                    Section {
                        Button("Alle Daten löschen", role: .destructive) { askErase = true }.foregroundStyle(Theme.danger)
                    } footer: {
                        Text("A31 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                            .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).padding(.top, 8)
                    }
                }
                .themedRows()
            }
            .listSectionSpacing(30)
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

    /// Abschnittstitel: deutlich größer als die Zeilen darunter.
    private func title(_ text: String) -> some View {
        SectionHeader(title: text).textCase(nil).padding(.bottom, 4)
    }

    private var reminders: some View {
        Section {
            Toggle("An Schichten erinnern", isOn: $setting.enabled)
            if setting.enabled {
                MenuRow(title: "Wie lange vorher?", selection: Binding(get: { customLead ? 0 : setting.leadMinutes }, set: { new in
                    withAnimation { customLead = new == 0 }
                    if new > 0 { setting.leadMinutes = new }
                }), options: [(60, "1 Stunde"), (120, "2 Stunden"), (0, "Andere Zeit")])
                if customLead {
                    StepField(value: $setting.leadMinutes, range: Reminders.leadRange, step: 5, spoken: leadText) { Text(leadText) }
                }
                NavigationLink { UrgentReminderView(on: $setting.asAlarm) } label: {
                    HStack {
                        Text("Bei „Nicht stören“")
                        Spacer(minLength: 12)
                        Text(setting.asAlarm ? "Ein" : "Aus").foregroundStyle(Theme.muted)
                    }
                }
            }
            if denied {
                Button { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } } label: {
                    Label("Mitteilungen sind aus. In iOS einschalten", systemImage: "bell.slash")
                }
            }
        } header: { title("Erinnerung") }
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
                    Text("Ist das iPhone stumm, bleibt sie stumm. Einen Wecker ersetzt sie nicht.")
                    Text("Erinnerungen reichen 14 Tage voraus. Öffne A31 ab und zu, damit neue Schichten dazukommen.")
                }
                .font(.app(15)).foregroundStyle(Theme.muted).padding(.top, 6)
            }
            .themedRows()
        }
        .font(.app(16))
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Bei „Nicht stören“")
        .navigationBarTitleDisplayMode(.inline)
    }
}
