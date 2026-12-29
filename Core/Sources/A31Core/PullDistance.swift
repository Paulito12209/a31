import Foundation

/// Rechnet das Nachgeben einer Scroll-Ansicht am Rand zurück in den Weg des Fingers.
/// iOS lässt den Inhalt dort immer zäher folgen; für „200 Punkte ziehen“ zählt aber der Finger.
public enum PullDistance {
    /// Federkonstante von iOS
    private static let give = 0.55

    /// - Parameters:
    ///   - overscroll: wie weit der Inhalt über den Rand hinaus steht
    ///   - height: Höhe der Scroll-Ansicht
    public static func finger(overscroll: Double, height: Double) -> Double {
        guard overscroll > 0, height > 0 else { return 0 }
        guard overscroll < height else { return .infinity }
        return overscroll / (give * (1 - overscroll / height))
    }

    /// Fortschritt von 0 bis 1 bis zur nötigen Strecke
    public static func progress(overscroll: Double, height: Double, needed: Double) -> Double {
        guard needed > 0 else { return 0 }
        return min(1, finger(overscroll: overscroll, height: height) / needed)
    }
}
