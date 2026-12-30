import SwiftUI
import UniformTypeIdentifiers

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var askName = false
    @State private var pickFile = false

    var body: some View {
        NavigationStack {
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
                        Text("Fotografiere den Plan. A31 erkennt deine Schichten und erinnert dich rechtzeitig.")
                            .font(.app(17)).foregroundStyle(Theme.muted)
                            .padding(.top, 10)
                        Spacer(minLength: 28)
                        Button("A31 einrichten") { askName = true }.buttonStyle(PrimaryButton())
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
            .navigationDestination(isPresented: $askName) { NameView() }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.a31Backup, .data]) { result in
                if case .success(let url) = result { model.receive(url) }
            }
        }
    }
}

private struct NameView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @FocusState private var focused: Bool

    private var ready: Bool { name.contains(where: \.isLetter) }

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 10) {
                    OnboardingArt(scene: .name)
                        .frame(height: min(164, max(54, area.size.height - 185)))
                    SerifHeading(before: "Dein ", serif: "Name")
                        .foregroundStyle(Theme.text)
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
                        .onSubmit(save)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 56)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius))
                        .overlay(RoundedRectangle(cornerRadius: Theme.tileRadius).strokeBorder(focused ? Theme.sky : Theme.border, lineWidth: 1.5))
                    Label("Nur auf diesem iPhone · Ohne Konto", systemImage: "lock")
                        .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .bottomBar {
            Button("Los geht’s", action: save).buttonStyle(PrimaryButton()).disabled(!ready)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }

    private func save() {
        guard ready else { return }
        model.change { try $0.setName(name) }
    }
}
