import A31Core
import SwiftUI
import UserNotifications

/// Die Einstellungen kommen von oben über die ganze Seite, anders als ein Blatt von unten.
struct SettingsLayer: View {
    @Environment(TabBarState.self) private var bar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            ZStack {
                if bar.settingsOpen {
                    SettingsView(close: bar.closeSettings)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape, bar.closeSettings)
                        // Ganz hinaus, samt der Fläche unter dem Home-Balken
                        .transition(reduceMotion ? .opacity : .offset(y: -(g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom + 40)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct SettingsView: View {
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    @State private var name = ""
    @State private var setting = ReminderSetting()
    @State private var loaded = false
    @State private var customLead = false
    @State private var denied = false
    @State private var askErase = false
    @State private var choosingTheme = false
    @State private var choosingBear = false
    @State private var lockBusy = false
    @State private var pull = PullProgress()
    /// Platz, den die Leiste unten über dem sicheren Bereich braucht
    @State private var barSpace: CGFloat = 0
    /// Einzug, den iOS den Abschnittstiteln gibt, je nach iPhone verschieden
    @State private var headerInset: CGFloat = 36

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField("Vor- und Nachname", text: $name)
                            .textContentType(.name).autocorrectionDisabled().submitLabel(.done)
                            .onSubmit(saveName)
                    } header: {
                        VStack(alignment: .leading, spacing: 26) {
                            SerifHeading(before: "Ein", serif: "stellungen").foregroundStyle(Theme.text)
                                .offset(x: Theme.screenPadding - headerInset) // bündig mit den Überschriften der anderen Seiten
                            title("Name im Schichtplan")
                        }
                        .textCase(nil)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("form")).minX } action: { headerInset = $0 }
                    }

                    reminders

                    Section {
                        MenuRow(title: "Erscheinungsbild", selection: $model.appearance, options: AppModel.Appearance.allCases.map { ($0, $0.label) })
                        SwatchRow(title: "Thema", current: Theme.current.swatch) { choosingTheme = true }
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
                .id(Theme.current) // Trennlinien übernehmen eine neue Farbe sonst erst beim nächsten Öffnen
            }
            .coordinateSpace(.named("form"))
            .scrollIndicators(.never)
            .listSectionSpacing(30)
            .font(.app(16))
            .foregroundStyle(Theme.text)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .contentMargins(.top, 12, for: .scrollContent)
            .pullAction(.bottom, distance: 240, progress: pull, action: close)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: barSpace).allowsHitTesting(false) }
            .overlay { CloseBar(progress: pull, space: $barSpace, close: close) }
            .ownHeader()
        }
        .bottomPanel("Thema", isPresented: $choosingTheme) {
            SwatchGrid(selection: Binding(
                get: { Theme.current },
                set: { theme in model.change { try $0.setTheme(theme) } }
            ), options: AppTheme.allCases.map(\.swatch))
        }
        .bottomPanel("Bärenfarbe", isPresented: $choosingBear) {
            SwatchGrid(selection: Binding(
                get: { model.bearColor },
                set: { color in model.change { try $0.setBearColor(color) } }
            ), options: BearColor.allCases.map(\.swatch))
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
                close()
            }
        } message: {
            Text("Schichten, Zeiten, Logbuch und Fotos auf diesem iPhone werden gelöscht. Das lässt sich nicht rückgängig machen.")
        }
    }

    /// Abschnittstitel: deutlich größer als die Zeilen darunter.
    private func title(_ text: String) -> some View {
        SectionHeader(title: text, color: Theme.highlight).textCase(nil).padding(.bottom, 4)
    }

    private var reminders: some View {
        Section {
            Toggle("An Schichten erinnern", isOn: $setting.enabled)
                .listRowSeparator(setting.enabled ? .hidden : .automatic, edges: .bottom)
            if setting.enabled {
                MenuRow(title: "Wie lange vorher?", selection: Binding(get: { customLead ? 0 : setting.leadMinutes }, set: { new in
                    withAnimation { customLead = new == 0 }
                    if new > 0 { setting.leadMinutes = new }
                }), options: [(60, "1 Stunde"), (120, "2 Stunden"), (0, "Andere Zeit")])
                    .listRowSeparator(.hidden, edges: .top) // gehört zum Schalter darüber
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

/// Leiste ganz unten, der Inhalt läuft verschwommen dahinter durch. Die ganze Fläche schließt.
/// Beim Weiterziehen am Ende füllt sie sich.
private struct CloseBar: View {
    let progress: PullProgress
    @Binding var space: CGFloat
    let close: () -> Void

    var body: some View {
        GeometryReader { g in
            let safe = g.safeAreaInsets.bottom
            // Ohne Home-Balken (iPhone SE) so hoch wie die Oberkante der Navigation, sonst mit Platz für den Balken
            let homeBar = safe > 0
            let height = homeBar ? 92 : FloatingTabBar.height + FloatingTabBar.gap(safeArea: safe)
            let done = progress.value
            Button(action: close) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.up").font(.system(size: 15, weight: .bold)).accessibilityHidden(true)
                    Text(done > 0.05 ? "Weiter ziehen" : "Schließen").font(.app(17, .semibold))
                }
                .foregroundStyle(Theme.text)
                .offset(y: homeBar ? -8 : 0) // etwas über der Mitte, weg vom Home-Balken
                .frame(maxWidth: .infinity).frame(height: height)
                .background {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        Theme.background.opacity(0.6)
                        Theme.tint.scaleEffect(x: done, anchor: .leading)
                    }
                }
                .overlay(alignment: .top) { Theme.border.frame(height: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen schließen")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
            .onChange(of: height - safe, initial: true) { _, new in space = max(0, new) }
        }
        .ignoresSafeArea(.keyboard)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
        .scrollIndicators(.never)
        .font(.app(16))
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Bei „Nicht stören“")
        .navigationBarTitleDisplayMode(.inline)
    }
}
