import SwiftUI

/// Eine Möglichkeit im Blatt, das beim Gedrückthalten von unten kommt.
struct PanelAction: Identifiable {
    let title: String
    let icon: String
    /// Erst im selben Blatt nachfragen, dann ausführen
    var question: PanelQuestion?
    var destructive = false
    var run: () -> Void = {}
    var id: String { title }

    static func delete(_ title: String = "Löschen", asking question: PanelQuestion) -> PanelAction {
        PanelAction(title: title, icon: "trash", question: question, destructive: true)
    }
}

/// Rückfrage vor dem Löschen.
struct PanelQuestion {
    let title: String
    var text: String?
    var confirm = "Löschen"
    let run: () -> Void
}

/// Das Blatt mit Möglichkeiten und Rückfragen, geteilt mit allem unter `hostsActionPanel`.
@MainActor
@Observable
final class ActionPanels {
    fileprivate var isOpen = false
    fileprivate private(set) var title = ""
    fileprivate private(set) var actions: [PanelAction] = []
    fileprivate private(set) var question: PanelQuestion?

    func show(_ title: String, _ actions: [PanelAction]) {
        guard !actions.isEmpty else { return }
        self.title = title
        self.actions = actions
        question = nil
        open()
    }

    func ask(_ question: PanelQuestion) {
        self.question = question
        open()
    }

    func close() { isOpen = false }

    fileprivate func choose(_ action: PanelAction) {
        guard isOpen else { return } // zweiter Tipp beim Ausblenden
        if let next = action.question {
            withAnimation(.smooth(duration: 0.25)) { question = next }
        } else {
            isOpen = false
            action.run()
        }
    }

    private func open() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isOpen = true
    }
}

extension View {
    /// Hier erscheint das Blatt. Einmal um die ganze App und um jedes Blatt von iOS, das selbst welche zeigt.
    func hostsActionPanel() -> some View { modifier(ActionPanelHost()) }

    /// Gedrückt halten zeigt die Möglichkeiten in einem Blatt von unten, Antippen bleibt wie es ist.
    func holdPanel(_ title: String, _ actions: @escaping () -> [PanelAction]) -> some View {
        modifier(HoldPanel(title: title, actions: actions))
    }
}

/// Roter Knopf, der erst im Blatt nachfragt.
struct AskButton: View {
    @Environment(ActionPanels.self) private var panels
    let title: String
    let question: PanelQuestion

    var body: some View {
        Button(title) { panels.ask(question) }.buttonStyle(SoftButton(color: Theme.danger))
    }
}

private struct ActionPanelHost: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var panels = ActionPanels()

    /// Von außen kommt etwas Neues: Rückfrage aus dem Widget, Umzugsdatei oder geteilte Bilder
    private var interrupted: Bool { model.asking != nil || model.incoming != nil || model.sharedImages != nil }

    func body(content: Content) -> some View {
        content
            .environment(panels)
            .bottomPanel(panels.question?.title ?? panels.title, close: panels.question == nil ? .icon : .none, isPresented: $panels.isOpen) {
                if let question = panels.question { ask(question) } else { list }
            }
            .onChange(of: interrupted) { _, new in if new { panels.close() } }
    }

    private var list: some View {
        VStack(spacing: 8) {
            ForEach(panels.actions) { action in
                Button { panels.choose(action) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: action.icon).font(.system(size: 17, weight: .semibold)).frame(width: 24)
                        Text(action.title).font(.app(16, .medium)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(action.destructive ? Theme.danger : Theme.text)
                    .padding(.horizontal, 20).frame(minHeight: 54)
                    .background(Theme.surface, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableCard())
            }
        }
    }

    /// „Abbrechen“ ist gefüllt und liegt unten, wo im Blatt davor „Löschen“ stand: ein doppelter Tipp löscht so nichts.
    private func ask(_ question: PanelQuestion) -> some View {
        VStack(spacing: 8) {
            if let text = question.text {
                Text(text).font(.app(16)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
            }
            Button(question.confirm) {
                guard panels.isOpen else { return }
                panels.isOpen = false
                withAnimation { question.run() }
            }
            .buttonStyle(SoftButton(color: Theme.danger, fill: .clear))
            Button("Abbrechen") { panels.isOpen = false }.buttonStyle(PrimaryButton())
        }
    }
}

private struct HoldPanel: ViewModifier {
    @Environment(ActionPanels.self) private var panels
    let title: String
    let actions: () -> [PanelAction]

    func body(content: Content) -> some View {
        content
            // Vorrang vor dem Knopf darunter: beim Loslassen löst er dann nicht mehr aus
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                panels.show(title, actions())
            })
            .accessibilityActions {
                ForEach(actions()) { action in Button(action.title) { if let q = action.question { panels.ask(q) } else { action.run() } } }
            }
    }
}
