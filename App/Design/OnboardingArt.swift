import SwiftUI

/// Die Zeichnung skaliert als Ganzes. Alle Zeilen sind abstrakte Platzhalter.
struct OnboardingArt: View {
    enum Scene { case scan, name, transfer }
    let scene: Scene

    private var size: CGSize {
        switch scene {
        case .scan: CGSize(width: 320, height: 282)
        case .name, .transfer: CGSize(width: 228, height: 116)
        }
    }

    var body: some View {
        GeometryReader { area in
            Group {
                switch scene {
                case .scan: scan
                case .name: name
                case .transfer: transfer
                }
            }
            .frame(width: size.width, height: size.height)
            .scaleEffect(min(area.size.width / size.width, area.size.height / size.height))
            .frame(width: area.size.width, height: area.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var scan: some View {
        ZStack {
            Circle().fill(Theme.sky.opacity(0.13)).frame(width: 246)
            Circle().stroke(Theme.sky.opacity(0.24), lineWidth: 1).frame(width: 274)
            sparkle(19).offset(x: -110, y: -86)
            sparkle(10).offset(x: -88, y: -101)
            VStack(spacing: 8) {
                HStack {
                    Capsule().frame(width: 46, height: 8)
                    Spacer()
                    ForEach(0..<3) { _ in Circle().frame(width: 6) }
                }
                .foregroundStyle(Theme.navy)
                .padding(.horizontal, 10)
                ForEach(0..<5) { index in
                    row(selected: index == 2)
                }
            }
            .frame(width: 184)
            .padding(12)
            .background(Theme.onHero, in: RoundedRectangle(cornerRadius: 19))
            .rotationEffect(.degrees(7))
            .offset(x: 37, y: -36)

            ScanningBear(color: .sky)
                .frame(width: 174)
                .offset(x: -66, y: 54)
            HStack(spacing: 8) {
                Image(systemName: "bell.fill")
                Text("06:00").font(.custom("Outfit-SemiBold", fixedSize: 19))
            }
            .foregroundStyle(Theme.navy)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Theme.pause, in: Capsule())
            .rotationEffect(.degrees(-6))
            .offset(x: 78, y: 79)
            sparkle(13).offset(x: 45, y: 119)
        }
    }

    private var name: some View {
        ZStack {
            row(selected: true).offset(y: 35)
            Image(.workingBear).resizable().frame(width: 144, height: 94)
                .offset(x: 13, y: -8)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 28)).foregroundStyle(Theme.navy, Theme.pause)
                .offset(x: 91, y: 35)
        }
    }

    private var transfer: some View {
        HStack(spacing: 10) {
            Image(systemName: "iphone")
            Image(systemName: "arrow.right").font(.system(size: 24, weight: .bold))
            Image(systemName: "iphone")
                .overlay { Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy)) }
        }
        .font(.system(size: 60, weight: .medium))
        .foregroundStyle(Theme.text)
        .background { Circle().fill(Theme.tint).frame(width: 110, height: 110) }
    }

    private func row(selected: Bool) -> some View {
        HStack(spacing: 8) {
            Capsule().frame(width: 40)
            ForEach(0..<5) { _ in Capsule().frame(width: 16) }
        }
        .foregroundStyle(Theme.navy.opacity(selected ? 1 : 0.18))
        .frame(height: 6)
        .padding(8)
        .background(selected ? Theme.sky : .clear, in: Capsule())
    }

    private func sparkle(_ width: CGFloat) -> some View {
        Image(systemName: "sparkle").font(.system(size: width)).foregroundStyle(Theme.pause)
    }
}
