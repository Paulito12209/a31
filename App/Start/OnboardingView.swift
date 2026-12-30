import A31Core
import SwiftUI
import UniformTypeIdentifiers

/// Erster Start: Begrüßung, Name, Erinnerung und Wecker, Aussehen. Der Name wird erst am Ende gespeichert,
/// denn mit ihm wechselt die App zur Startseite.
struct OnboardingView: View {
    fileprivate enum Step: Int, CaseIterable {
        case name, reminders, look

        var title: (before: String, serif: String) {
            switch self {
            case .name: ("Dein ", "Name")
            case .reminders: ("Nie mehr ", "zu spät")
            case .look: ("Ganz ", "dein Stil")
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var path: [Step] = []
    @State private var name = ""
    @State private var pickFile = false

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 0) {
                        OnboardingArt(scene: .scan)
                            .padding(10)
                            .frame(minHeight: 230, maxHeight: 430)
                            .background(Theme.hero, in: RoundedRectangle(cornerRadius: Theme.heroRadius))
                        Spacer(minLength: 24)
                        SerifHeading(before: "Dein Schichtplan,\n", serif: "immer dabei.")
                            .foregroundStyle(Theme.text)
                        Text("Fotografiere den Plan. A31 erkennt deine Schichten und \(AlarmCenter.isSupported ? "erinnert oder weckt" : "erinnert") dich rechtzeitig.")
                            .font(.app(17)).foregroundStyle(Theme.muted)
                            .padding(.top, 16)
                        Spacer(minLength: 28)
                        Button("A31 einrichten") { path = [.name] }.buttonStyle(PrimaryButton())
                        Button("Daten vom alten iPhone übernehmen") { pickFile = true }
                            .font(.app(15, .medium)).foregroundStyle(Theme.accent)
                            .frame(minHeight: 44)
                            .padding(.top, 6)
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.screenPadding)
                    .padding(.vertical, 12)
                    .frame(minHeight: area.size.height)
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { step in
                Group {
                    switch step {
                    case .name: NameView(name: $name) { path.append(.reminders) }
                    case .reminders: RemindersStep { path.append(.look) }
                    case .look: LookStep { model.change { try $0.setName(name) } }
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { StepBar(step: step) }
            }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.a31Backup, .data]) { result in
                if case .success(let url) = result { model.receive(url) }
            }
        }
    }
}

/// Überschrift in der Mitte, rechts die Punkte
private struct StepBar: ToolbarContent {
    let step: OnboardingView.Step

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            SerifHeading(before: step.title.before, serif: step.title.serif, inBar: true)
                .foregroundStyle(Theme.text)
                .dynamicTypeSize(...DynamicTypeSize.xLarge) // die Leiste wächst nicht mit
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing) { StepDots(step: step) }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) { StepDots(step: step) }
        }
    }
}

/// Wo man beim Einrichten gerade ist
private struct StepDots: View {
    let step: OnboardingView.Step

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingView.Step.allCases, id: \.self) { s in
                Capsule().fill(s == step ? Theme.primary : Theme.border).frame(width: s == step ? 22 : 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schritt \(step.rawValue + 1) von \(OnboardingView.Step.allCases.count)")
    }
}

private struct NameView: View {
    @Binding var name: String
    let next: () -> Void
    @FocusState private var focused: Bool

    private var ready: Bool { name.contains(where: \.isLetter) }

    var body: some View {
        GeometryReader { area in
            // Der Bär bekommt den Platz, den Text und Feld (157) übrig lassen
            let art = min(150, max(54, area.size.height - 157))
            ScrollView {
                VStack(spacing: 20) {
                    OnboardingArt(scene: .name)
                        .frame(height: art)
                    Text("Schreib ihn wie im Plan, damit A31 deine Zeile findet.")
                        .font(.app(16)).foregroundStyle(Theme.muted)
                    TextField("Vor- und Nachname", text: $name)
                        .font(.app(20, .medium))
                        .foregroundStyle(Theme.text)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($focused)
                        .onSubmit(submit)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius))
                        .overlay(RoundedRectangle(cornerRadius: Theme.tileRadius).strokeBorder(focused ? Theme.sky : Theme.border, lineWidth: 1.5))
                    Label("Nur auf diesem iPhone · Ohne Konto", systemImage: "lock")
                        .font(.app(13, relativeTo: .footnote)).foregroundStyle(Theme.muted.opacity(0.75))
                        // Nebensache: Ist es mit Tastatur eng, macht er dem Bären Platz
                        .opacity(area.size.height - art >= 190 ? 1 : 0)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .bottomBar {
            Button("Weiter", action: submit).buttonStyle(PrimaryButton()).disabled(!ready)
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private func submit() {
        guard ready else { return }
        focused = false
        next()
    }
}

/// Seite beim Einrichten mit Bild, Überschrift und denselben Zeilen wie in den Einstellungen.
private struct FormStep<Art: View, Rows: View>: View {
    let text: String
    let button: String
    let action: () -> Void
    @ViewBuilder let art: Art
    @ViewBuilder let rows: Rows

    var body: some View {
        Form {
            Section {
                VStack(spacing: 20) {
                    art
                    Text(text).font(.app(16)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            rows.themedRows()
        }
        .scrollIndicators(.never)
        .contentMargins(.top, 4, for: .scrollContent)
        .listSectionSpacing(24)
        .font(.app(16))
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .bottomBar { Button(button, action: action).buttonStyle(PrimaryButton()) }
        .background(Theme.background.ignoresSafeArea())
    }
}

private struct RemindersStep: View {
    @Environment(AppModel.self) private var model
    let next: () -> Void
    @State private var busy = false

    var body: some View {
        FormStep(text: "Wie soll sich A31 vor deinen Schichten melden?", button: "Weiter", action: finish) {
            OnboardingArt(scene: .reminders).frame(height: 150)
        } rows: {
            Section { ReminderRows(setting: Binding(get: { model.reminder }, set: { new in model.change { try $0.save(new) } })) }
        }
        .disabled(busy)
    }

    /// Jetzt nach Mitteilungen fragen, solange klar ist, wofür.
    private func finish() {
        busy = true
        Task {
            if model.reminder.enabled { await ReminderCenter.shared.askIfNeeded() }
            busy = false
            next()
        }
    }
}

private struct LookStep: View {
    @Environment(AppModel.self) private var model
    let done: () -> Void
    @State private var choosingBear = false

    var body: some View {
        FormStep(text: "Du kannst alles später ändern: in den Einstellungen, oben rechts am Zahnrad.", button: "Los geht’s", action: done) {
            LookPreview()
        } rows: {
            Section {
                SwatchGrid(selection: Binding(
                    get: { Theme.current },
                    set: { theme in model.change { try $0.setTheme(theme) } }
                ), options: AppTheme.allCases.map(\.swatch))
                    .padding(.vertical, 8)
            }
            Section { LookRows(choosingBear: $choosingBear) }
        }
        .bearPanel(isPresented: $choosingBear)
    }
}

/// Kleine Vorschau: Farbe, Maskottchen und Leiste ändern sich sofort mit.
private struct LookPreview: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 12) {
            ScanningBear(color: model.mascot, centered: true).frame(height: 84)
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    ForEach([AppTab.home, .plans, .more], id: \.self) { tab in
                        VStack(spacing: 2) {
                            TabIcon(tab: tab).stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 20)
                            if model.showsTabNames { Text(tab.shortTitle).font(.app(11, .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
                        }
                        .foregroundStyle(tab == .home ? Theme.navy : .white)
                        .frame(width: 62, height: 46)
                        .background(tab == .home ? Theme.navActive : .clear, in: Capsule())
                    }
                }
                .padding(5)
                .background(Theme.nav, in: Capsule())
                Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(Theme.nav, in: Circle())
            }
        }
        .dynamicTypeSize(.large) // Bild, wächst nicht mit der Schrift
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .deco(150, Theme.decoOnTint, x: 46, y: -56)
        .background(Theme.tint)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
