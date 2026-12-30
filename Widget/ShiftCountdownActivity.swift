import A31Core
import ActivityKit
import SwiftUI
import WidgetKit

/// Countdown bis zur Schicht: Dynamic Island und Sperrbildschirm.
struct ShiftCountdownActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShiftAttributes.self) { context in
            let shift = context.attributes.shift
            let _ = SharedTheme.apply()
            HStack {
                ShiftText(shift: shift, started: context.isStale)
                Spacer()
                CountdownRing(shift: shift, started: context.isStale)
            }
            .padding(18)
            .foregroundStyle(Theme.onHero)
            .activityBackgroundTint(Theme.hero)
            .activitySystemActionForegroundColor(Theme.onHero)
        } dynamicIsland: { context in
            let shift = context.attributes.shift
            let started = context.isStale
            SharedTheme.apply()
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ShiftText(shift: shift, started: started).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownRing(shift: shift, started: started).padding(.trailing, 6)
                }
            } compactLeading: {
                AppMark()
            } compactTrailing: {
                HStack(spacing: 6) {
                    Text(Dates.time(started ? shift.end : shift.start)).font(.app(15, .semibold)).monospacedDigit().foregroundStyle(Theme.sky)
                    SmallRing(span: shift.span(started))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(started ? "Schicht läuft bis \(Dates.time(shift.end)) Uhr" : "Schicht beginnt um \(Dates.time(shift.start)) Uhr")
            } minimal: {
                SmallRing(span: shift.span(started))
            }
            .keylineTint(Theme.sky)
        }
    }
}

struct AppMark: View {
    var body: some View {
        Image.themed("AppZeichen").resizable().frame(width: 24, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityLabel("A31")
    }
}

private extension ShiftTime {
    func span(_ started: Bool) -> ClosedRange<Date> {
        started ? start...end : start.addingTimeInterval(-ShiftCountdown.lead)...start
    }
}

private struct ShiftText: View {
    let shift: ShiftTime
    let started: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                AppMark()
                Text(started ? "Läuft seit" : "Schicht um").font(.app(14, .medium))
            }
            Text(Dates.time(shift.start)).font(.app(38, .bold)).monospacedDigit()
            Text("bis \(Dates.time(shift.end)) Uhr").font(.app(14)).opacity(0.8)
        }
        .foregroundStyle(Theme.onHero)
        .lineLimit(1).fixedSize()
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .combine)
    }
}

private struct CountdownRing: View {
    let shift: ShiftTime
    let started: Bool

    var body: some View {
        ZStack {
            DotRing(span: shift.span(started), dot: 9)
            VStack(spacing: 0) {
                Text(timerInterval: shift.span(started), countsDown: true)
                    .font(.app(17, .bold)).monospacedDigit().multilineTextAlignment(.center)
                Text(started ? "bis Ende" : "bis Beginn").font(.app(13)).opacity(0.8)
            }
            .foregroundStyle(Theme.onHero)
            .frame(width: 74)
        }
        .frame(width: 108, height: 108)
        .dynamicTypeSize(.large)
    }
}

/// Groß gezeichnet und verkleinert, damit Ring und Punkte zueinander passen.
struct SmallRing: View {
    let span: ClosedRange<Date>
    var countsDown = true
    var color = Theme.sky

    var body: some View {
        DotRing(span: span, countsDown: countsDown, color: color, dot: 13).frame(width: 88, height: 88)
            .scaleEffect(0.25).frame(width: 22, height: 22)
    }
}

/// Zwölf Punkte im Kreis. Darunter läuft ein Ring von iOS ab, der auch ohne die App weiterzählt.
struct DotRing: View {
    let span: ClosedRange<Date>
    var countsDown = true
    var color = Theme.sky
    let dot: CGFloat

    var body: some View {
        ZStack {
            Dots(size: dot).fill(Color.white.opacity(0.22))
            // Der Ring von iOS ist schmaler als große Punkte, darum liegt ein zweiter innen daneben
            ZStack {
                ring
                ring.scaleEffect(0.86)
            }
            .mask { Dots(size: dot) }
        }
        .accessibilityHidden(true)
    }

    private var ring: some View {
        ProgressView(timerInterval: span, countsDown: countsDown) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.circular)
            .tint(color)
    }
}

private struct Dots: Shape {
    let size: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = (min(rect.width, rect.height) - size) / 2
        for i in 0..<12 {
            let angle = (Double(i) + 0.5) * .pi / 6 - .pi / 2
            path.addEllipse(in: CGRect(x: rect.midX + cos(angle) * radius - size / 2, y: rect.midY + sin(angle) * radius - size / 2, width: size, height: size))
        }
        return path
    }
}
