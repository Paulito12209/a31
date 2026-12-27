import A31Core
import ActivityKit
import Foundation

/// Beschreibt den Countdown bis zur Schicht. Gehört zu App und Widget, enthält nur Beginn und Ende.
struct ShiftAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}

    let shift: ShiftTime
}

/// Laufende Zeiterfassung. Der Inhalt wechselt zwischen Arbeit, Pause und Feierabend.
struct TrackingAttributes: ActivityAttributes {
    typealias ContentState = TrackingDisplay

    let createdAt: Date
}
