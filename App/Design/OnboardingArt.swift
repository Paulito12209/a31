import SwiftUI

/// Die Zeichnung skaliert als Ganzes. Alle Zeilen sind abstrakte Platzhalter.
struct OnboardingArt: View {
    enum Scene { case scan, name, reminders, transfer }
    let scene: Scene
    @Environment(AppModel.self) private var model

    private var size: CGSize {
        switch scene {
        case .scan: CGSize(width: 320, height: 282)
        case .reminders: CGSize(width: 290, height: 150)
        case .name, .transfer: CGSize(width: 228, height: 116)
        }
    }

    var body: some View {
        GeometryReader { area in
            Group {
                switch scene {
                case .scan: scan
                case .name: name
                case .reminders: ReminderArt()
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

            ScanningBear(color: model.mascot)
                .frame(width: 174)
                .offset(x: -66, y: 54)
            HStack(spacing: 8) {
                Image(systemName: AlarmCenter.isSupported ? "alarm.fill" : "bell.fill")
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
            Image(.workingBear).resizable().fur(model.bearColor).frame(width: 144, height: 94)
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

/// Mitteilung und Wecker, auch auf der Karte „Erinnerung“ der Startseite.
struct ReminderArt: View {
    var body: some View {
        ZStack {
            HStack(spacing: 10) {
                Image(systemName: "bell.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.navy)
                    .frame(width: 38, height: 38).background(Theme.sky, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Schicht").font(.custom("Outfit-Bold", fixedSize: 14))
                    Text("Heute von 06:00 bis 14:00 Uhr").font(.custom("Outfit-Regular", fixedSize: 13)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.text)
            .padding(11).frame(width: 268)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Theme.navy.opacity(0.15), radius: 8, y: 4)
            .rotationEffect(.degrees(-3))
            .offset(y: AlarmCenter.isSupported ? -30 : 0)
            if AlarmCenter.isSupported {
                HStack(spacing: 10) {
                    Image(systemName: "alarm.fill").font(.system(size: 22, weight: .semibold))
                    Text("04:30").font(.custom("Outfit-Bold", fixedSize: 28)).monospacedDigit()
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20).frame(height: 58)
                .background(Theme.nav, in: Capsule())
                .shadow(color: Theme.navy.opacity(0.2), radius: 8, y: 4)
                .rotationEffect(.degrees(3))
                .offset(x: 46, y: 34)
            }
        }
    }
}
