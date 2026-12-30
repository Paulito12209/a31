import SwiftUI

/// Hohe Karten vor dem Scannen: was die App macht und wie das Foto gelingt.
struct ScanCard: View {
    enum Topic: CaseIterable, Hashable {
        case photo, whole, clear

        var title: String {
            switch self {
            case .photo: "Aushang fotografieren"
            case .whole: "Ganzer Plan"
            case .clear: "Gut lesbar"
            }
        }
    }

    @Environment(AppModel.self) private var model
    let topic: Topic

    private var text: String {
        switch topic {
        case .photo: "Gesucht wird „\(model.name ?? "")“"
        case .whole: "Tage oben, Namen links"
        case .clear: "Gerade und ohne Schatten"
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            art.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 12).accessibilityHidden(true)
            Group {
                Text(topic.title).font(.app(24, .bold, relativeTo: .title2))
                Text(text).font(.app(16))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .deco(180, Theme.decoOnTint, x: 56, y: -66)
        .background(Theme.tint)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var art: some View {
        switch topic {
        case .photo:
            ScanningBear(color: model.mascot, centered: true).frame(maxHeight: 240)
        case .whole:
            PlanSheet()
                .padding(18)
                .overlay { FinderCorners().stroke(Theme.text, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)) }
        case .clear:
            PlanSheet()
                .padding(18)
                .overlay(alignment: .topTrailing) { badge("sun.max.fill", ink: Theme.navy, fill: Theme.sky) }
                .overlay(alignment: .bottomLeading) { badge("checkmark", ink: Theme.onPrimary, fill: Theme.primary) }
        }
    }

    private func badge(_ icon: String, ink: Color, fill: Color) -> some View {
        Image(systemName: icon).font(.system(size: 24, weight: .bold)).foregroundStyle(ink)
            .frame(width: 56, height: 56).background(fill, in: Circle())
    }
}

/// Angedeuteter Aushang: Tage oben, Namen links, Schichten in der Mitte.
private struct PlanSheet: View {
    var body: some View {
        Canvas { ctx, size in
            let u = size.width / 220
            func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
                ctx.fill(Path(roundedRect: CGRect(x: x * u, y: y * u, width: w * u, height: h * u), cornerRadius: h * u / 2), with: .color(color))
            }
            ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: 36 * u)), with: .color(Theme.navy))
            for day in 0..<5 { bar(70 + CGFloat(day) * 29, 14, 18, 8, .white) }
            let shifts: [[Int]] = [[0, 1, 3], [1, 2, 4], [0, 2, 3], [2, 3, 4]]
            for (row, days) in shifts.enumerated() {
                let y = 50 + CGFloat(row) * 29
                if row > 0 { bar(10, y - 9, 200, 1.5, Theme.navActive) }
                bar(12, y + 2, 44, 8, Theme.navy)
                for day in days { bar(68 + CGFloat(day) * 29, y, 22, 12, Theme.sky) }
            }
        }
        .aspectRatio(220 / 166, contentMode: .fit)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Theme.navy.opacity(0.2), radius: 8, y: 4)
        .frame(maxWidth: 270)
    }
}

/// Vier Ecken wie im Sucher der Kamera
private struct FinderCorners: Shape {
    func path(in r: CGRect) -> Path {
        let l: CGFloat = 28
        var p = Path()
        for (x, y, dx, dy) in [(r.minX, r.minY, l, l), (r.maxX, r.minY, -l, l), (r.maxX, r.maxY, -l, -l), (r.minX, r.maxY, l, -l)] {
            p.move(to: CGPoint(x: x + dx, y: y))
            p.addLine(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy))
        }
        return p
    }
}
