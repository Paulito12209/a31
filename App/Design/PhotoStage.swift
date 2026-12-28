import SwiftUI

/// Was ein großes Bild an seinen Rahmen meldet: antippen und nach unten ziehen.
struct PhotoTouches {
    enum Pull {
        case moved(CGFloat)
        case ended(close: Bool)
    }

    var tap: () -> Void = {}
    var pull: (Pull) -> Void = { _ in }
}

/// Rahmen für Bilder in voller Größe: oben X und Titel, unten die Aktionen, beide auf verschwommener Leiste mit Kante.
/// Antippen blendet die Leisten aus und ein. Nach unten ziehen schließt, das X bleibt als zweiter Weg.
struct PhotoStage<Photo: View, Title: View, Actions: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let photo: (PhotoTouches) -> Photo
    @ViewBuilder let title: () -> Title
    @ViewBuilder let actions: () -> Actions
    @State private var bars = true
    @State private var pull: CGFloat = 0

    private var showsBars: Bool { bars && pull == 0 }

    var body: some View {
        photo(PhotoTouches(tap: { bars.toggle() }, pull: pulled))
            .ignoresSafeArea()
            .scaleEffect(1 - min(pull, 400) / 400 * 0.12)
            .offset(y: pull)
            .background(Color.black.opacity(1 - min(pull, 500) / 500).ignoresSafeArea())
            .overlay {
                VStack(spacing: 0) {
                    HStack {
                        RoundIcon(icon: "xmark", label: "Schließen") { dismiss() }
                        Spacer()
                    }
                    .overlay { title().font(.app(16, .semibold)).foregroundStyle(.white).allowsHitTesting(false) }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
                    .background { PhotoBar(edge: .top) }
                    Spacer(minLength: 0)
                    if Actions.self != EmptyView.self {
                        HStack { actions() }
                            .padding(.horizontal, 24).padding(.vertical, 10)
                            .background { PhotoBar(edge: .bottom) }
                    }
                }
                .opacity(showsBars ? 1 : 0)
                .allowsHitTesting(showsBars)
                .accessibilityHidden(!showsBars)
                .animation(.easeInOut(duration: 0.2), value: showsBars)
            }
            .accessibilityAction(.escape) { dismiss() }
            .statusBarHidden(!bars)
            .presentationBackground(.clear)
            .preferredColorScheme(.dark)
    }

    private func pulled(_ step: PhotoTouches.Pull) {
        switch step {
        case .moved(let y): pull = max(0, y)
        case .ended(close: false): withAnimation(.snappy(duration: 0.28)) { pull = 0 }
        case .ended(close: true):
            withAnimation(.easeOut(duration: 0.22)) { pull = 1200 } completion: {
                // Das Bild ist schon weg, also ohne zweite Bewegung schließen
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { dismiss() }
            }
        }
    }
}

/// Verschwommene Leiste über einem Bild, zur Bildseite hin mit feiner Kante. Lässt Berührungen zum Bild durch.
private struct PhotoBar: View {
    let edge: VerticalEdge

    var body: some View {
        Rectangle().fill(.ultraThinMaterial)
            .overlay(Color.black.opacity(0.4))
            .overlay(alignment: edge == .top ? .bottom : .top) { Color.white.opacity(0.22).frame(height: 1) }
            .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
            .allowsHitTesting(false)
    }
}

struct RoundIcon: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 46, height: 46).background(.white.opacity(0.16), in: Circle())
        }
        .accessibilityLabel(label)
    }
}
