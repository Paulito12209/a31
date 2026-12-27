import A31Core
import SwiftUI
import UniformTypeIdentifiers

/// Zwei kurze Seiten: Was macht die App, und wie heißt du? Passt auch auf ein kleines iPhone ohne Scrollen.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var askName = false
    @State private var pickFile = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScanAnimation()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.07, green: 0.106, blue: 0.36), in: RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous))
                    .padding(.bottom, 22)
                    .layoutPriority(-1)
                (Text("Dein Schichtplan,\n").font(.app(28, .bold, relativeTo: .title)) + Text("immer dabei.").font(.serif(32)))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Fotografiere den Aushang. Die App findet deine Zeile und erinnert dich an jede Schicht.")
                    .font(.app(16)).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Dots(index: 0).padding(.vertical, 18)
                Button("Weiter") { askName = true }.buttonStyle(PrimaryButton())
                Button("Daten vom alten iPhone holen") { pickFile = true }
                    .font(.app(15, .medium)).foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                    .padding(.top, 4)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 8)
            .background(Theme.background.ignoresSafeArea())
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $askName) { NameView() }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.a31Backup, .data]) { result in
                if case .success(let url) = result { model.receive(url) }
            }
        }
    }
}

private struct Dots: View {
    let index: Int
    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<2, id: \.self) { i in
                Capsule().fill(i == index ? Theme.primary : Theme.border).frame(width: i == index ? 22 : 7, height: 7)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct NameView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @FocusState private var focused: Bool

    private var ready: Bool { name.contains(where: \.isLetter) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Wie heißt du?").font(.app(30, .bold, relativeTo: .title)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text("So wie im Schichtplan. Damit findet die App deine Zeile.").font(.app(16)).foregroundStyle(Theme.muted)
            TextField("Vor- und Nachname", text: $name)
                .font(.app(20, .medium))
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(save)
                .padding(.horizontal, 20)
                .frame(minHeight: 60)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous).strokeBorder(focused ? Theme.sky : Theme.border, lineWidth: 1.5))
                .padding(.top, 14)
            Label("Bleibt auf diesem iPhone. Kein Konto, kein Passwort.", systemImage: "lock")
                .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.screenPadding)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// Schleife: Plan erscheint, Lichtstreifen läuft darüber, die eigene Zeile leuchtet, drei Schichten springen heraus.
private struct ScanAnimation: View {
    private enum Step: CaseIterable { case sheet, scan, row, pills }
    @Environment(\.accessibilityReduceMotion) private var still

    private let pills = ["Mo 6–14", "Mi 13–21", "Fr 9–17"]

    var body: some View {
        GeometryReader { geo in
            let height = min(geo.size.height * 0.62, 230)
            if still {
                scene(.pills, height: height).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PhaseAnimator(Step.allCases) { step in
                    scene(step, height: height).frame(maxWidth: .infinity, maxHeight: .infinity)
                } animation: { step in
                    switch step {
                    case .sheet: return .easeInOut(duration: 0.6)
                    case .scan: return .linear(duration: 1.4)
                    case .row: return .easeOut(duration: 0.5)
                    case .pills: return .bouncy(duration: 0.8).delay(0.3)
                    }
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func scene(_ step: Step, height: CGFloat) -> some View {
        let found = step == .row || step == .pills
        let line = height / 9
        return VStack(spacing: 18) {
            VStack(spacing: line * 0.45) {
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 6) {
                        Capsule().fill(row == 0 ? Color.clear : Color(white: 0.75)).frame(width: height * 0.26)
                        ForEach(0..<5, id: \.self) { col in
                            Capsule().fill(row == 0 ? Color(white: 0.6) : (row + col) % 3 == 0 ? Color(white: 0.93) : Color(white: 0.8))
                        }
                    }
                    .frame(height: line * 0.6)
                    .padding(.vertical, line * 0.12)
                    .padding(.horizontal, 6)
                    .background(row == 3 && found ? Theme.sky.opacity(0.75) : .clear, in: Capsule())
                }
            }
            .padding(14)
            .frame(width: height * 1.3, height: height)
            .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.sky, .clear], startPoint: .top, endPoint: .bottom))
                    .frame(height: 26)
                    .offset(y: step == .sheet ? 0 : height - 26)
                    .opacity(step == .scan ? 1 : 0)
            }
            .rotationEffect(.degrees(-3))

            HStack(spacing: 8) {
                ForEach(pills, id: \.self) { p in
                    Text(p)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.07, green: 0.106, blue: 0.36))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Theme.sky, in: Capsule())
                }
            }
            .scaleEffect(step == .pills ? 1 : 0.6)
            .opacity(step == .pills ? 1 : 0)
            .offset(y: step == .pills ? 0 : -24)
        }
    }
}
