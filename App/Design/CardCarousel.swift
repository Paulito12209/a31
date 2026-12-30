import SwiftUI

/// Große Karten zum seitlichen Wischen, darunter Punkte zum Antippen. Alle Karten sind gleich hoch.
struct CardCarousel<Item: Hashable, Card: View>: View {
    let items: [Item]
    /// Name der Karte für VoiceOver
    let label: (Item) -> String
    /// steigt, wenn es zurück zur ersten Karte gehen soll
    var rewind = 0
    @ViewBuilder let card: (Item) -> Card
    @State private var current: Item?

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(items, id: \.self) { card($0).containerRelativeFrame(.horizontal) }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Theme.screenPadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: current) { old, _ in old != nil }
            dots
        }
        .onChange(of: rewind) { withAnimation(.smooth) { current = items.first } }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                let active = item == (current ?? items.first)
                Button { withAnimation(.smooth) { current = item } } label: {
                    Capsule().fill(active ? Theme.primary : Theme.border)
                        .frame(width: active ? 22 : 8, height: 8)
                        .padding(.horizontal, 4).frame(height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(item))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .animation(.snappy, value: current)
    }
}
