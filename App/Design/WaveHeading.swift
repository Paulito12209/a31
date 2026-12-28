import SwiftUI

/// Überschrift in der Mitte, links und rechts läuft eine Sinuskurve bis zum Rand.
struct WaveHeading: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            wave
            Text(title).font(.app(15, .semibold)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).layoutPriority(1)
            wave
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var wave: some View {
        SineWave().stroke(Theme.sky.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            .frame(height: 5).frame(minWidth: 16, maxWidth: .infinity).accessibilityHidden(true)
    }
}

/// Immer ganze Wellen, damit beide Seiten sauber auf der Mittellinie enden.
private struct SineWave: Shape {
    func path(in rect: CGRect) -> Path {
        let waves = max(1, (rect.width / 18).rounded())
        return Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            for x in stride(from: CGFloat(1), through: rect.width, by: 1) {
                p.addLine(to: CGPoint(x: rect.minX + x, y: rect.midY - sin(x / rect.width * waves * 2 * .pi) * rect.height / 2))
            }
        }
    }
}
