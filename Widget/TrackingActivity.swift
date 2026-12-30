import A31Core
import ActivityKit
import SwiftUI
import WidgetKit

/// Laufende Zeiterfassung: Arbeit, Pause und kurz die Summe nach dem Feierabend.
struct TrackingActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrackingAttributes.self) { context in
            let _ = SharedTheme.apply()
            VStack(spacing: 10) {
                HStack {
                    TrackingText(display: context.state)
                    Spacer()
                    TrackingRing(display: context.state)
                }
                TrackingButtons(display: context.state)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .foregroundStyle(Theme.onHero)
            .activityBackgroundTint(Theme.hero)
            .activitySystemActionForegroundColor(Theme.onHero)
        } dynamicIsland: { context in
            let display = context.state
            SharedTheme.apply()
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { TrackingText(display: display).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { TrackingRing(display: display).padding(.trailing, 6) }
                DynamicIslandExpandedRegion(.bottom) { TrackingButtons(display: display).padding(.top, 6) }
            } compactLeading: {
                AppMark()
            } compactTrailing: {
                HStack(spacing: 5) {
                    Clock(display: display).font(.app(14, .semibold)).foregroundStyle(display.color)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 54)
                    SmallRing(span: display.span, countsDown: false, color: display.color)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(display.title)
            } minimal: {
                SmallRing(span: display.span, countsDown: false, color: display.color)
            }
            .keylineTint(display.color)
        }
    }
}

private extension TrackingDisplay {
    var color: Color { phase == .onBreak ? Theme.pause : Theme.sky }

    var title: String {
        switch phase {
        case .working: "Arbeit läuft"
        case .onBreak: "Pause läuft"
        case .done: "Feierabend"
        }
    }

    var detail: String {
        switch phase {
        case .working, .onBreak: "seit \(Dates.time(since)) Uhr"
        case .done: breaks >= 60 ? "\(Dates.hm(breaks)) Pause" : "ohne Pause"
        }
    }

    /// Bei Feierabend liegt die Spanne in der Vergangenheit, alle Punkte sind gefüllt.
    var span: ClosedRange<Date> { min(since, fullAt)...fullAt }
}

/// Zählt hoch, solange etwas läuft. iOS rechnet selbst weiter, auch ohne die App.
private struct Clock: View {
    let display: TrackingDisplay

    var body: some View {
        if display.phase == .done {
            Text(Dates.hm(display.worked)).monospacedDigit()
        } else {
            Text(timerInterval: display.countFrom...display.countFrom.addingTimeInterval(24 * Dates.hour), countsDown: false)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

private struct TrackingText: View {
    let display: TrackingDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                AppMark()
                Text(display.title).font(.app(14, .medium)).fixedSize()
            }
            Clock(display: display).font(.app(30, .bold)).frame(width: 132, alignment: .leading)
            Text(display.detail).font(.app(13)).opacity(0.8).fixedSize()
        }
        .foregroundStyle(Theme.onHero)
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .combine)
    }
}

private struct TrackingRing: View {
    let display: TrackingDisplay

    var body: some View {
        DotRing(span: display.span, countsDown: false, color: display.color, dot: 7).frame(width: 74, height: 74)
    }
}

/// Öffnen nur die App. Gestempelt wird erst nach der Rückfrage.
private struct TrackingButtons: View {
    let display: TrackingDisplay

    var body: some View {
        if !display.actions.isEmpty {
            HStack(spacing: 10) {
                ForEach(display.actions) { action in
                    let main = action != .endShift
                    Link(destination: action.url) {
                        Text(label(action)).font(.app(15, .semibold))
                            .foregroundStyle(main ? Theme.navy : Theme.onHero)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(main ? display.color : Color.white.opacity(0.18), in: Capsule())
                    }
                }
            }
            .dynamicTypeSize(.large)
        }
    }

    private func label(_ action: TrackingAction) -> String {
        switch action {
        case .startShift: "Starten"
        case .startBreak: "Pause"
        case .endBreak: "Weiterarbeiten"
        case .endShift: "Feierabend"
        }
    }
}
