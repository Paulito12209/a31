import SwiftUI

extension View {
    /// Niedriges Blatt von unten über die volle Breite. Die Blätter von iOS halten seit iOS 26 bei
    /// geringer Höhe immer Abstand zum Rand, das lässt sich dort nicht abschalten.
    /// Gehört an eine Ansicht, die den ganzen Bildschirm füllt.
    func bottomPanel<Content: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(BottomPanel(title: title, isPresented: isPresented, panel: content))
    }
}

private struct BottomPanel<Panel: View>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    @Binding var isPresented: Bool
    @ViewBuilder let panel: () -> Panel
    /// So weit ist das Blatt gerade nach unten gezogen
    @State private var drag: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: isPresented ? .ignore : .contain)
            .accessibilityHidden(isPresented)
            .overlay {
                ZStack(alignment: .bottom) {
                    if isPresented {
                        Color.black.opacity(0.25).ignoresSafeArea()
                            .onTapGesture(perform: close)
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        sheet.transition(reduceMotion ? .opacity : .move(edge: .bottom))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .animation(.smooth(duration: 0.35), value: isPresented)
            }
    }

    private var sheet: some View {
        VStack(spacing: 14) {
            Capsule().fill(Theme.muted.opacity(0.4)).frame(width: 38, height: 5).accessibilityHidden(true)
            Text(title).font(.app(17, .semibold)).foregroundStyle(Theme.text).lineLimit(1).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(alignment: .trailing) {
                    Button(action: close) {
                        Text("Fertig").font(.app(16, .semibold)).foregroundStyle(Theme.text)
                            .padding(.horizontal, 18).frame(height: 44)
                            .background(Theme.soft, in: Capsule())
                    }
                    .buttonStyle(PressableCard())
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            panel()
        }
        .padding(.horizontal, Theme.screenPadding)
        .padding(.top, 8).padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Theme.heroRadius, topTrailingRadius: Theme.heroRadius, style: .continuous)
                .fill(Theme.background)
                .padding(.bottom, -600) // auch unter dem Home-Balken und beim Hochziehen keine Lücke
        }
        .contentShape(Rectangle())
        .offset(y: drag)
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { drag = $0.translation.height > 0 ? $0.translation.height : $0.translation.height * 0.1 }
                .onEnded { g in
                    if g.translation.height > 80 || g.predictedEndTranslation.height > 200 { close() } else { withAnimation(.snappy) { drag = 0 } }
                }
        )
        .onAppear { drag = 0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private func close() { isPresented = false }
}
