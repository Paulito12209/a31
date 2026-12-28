/// Seiten der App. „Startseite“ steht immer in der Leiste, „Mehr“ nur, solange noch etwas fehlt. Die übrigen lassen sich anpinnen.
public enum AppTab: String, CaseIterable, Hashable, Sendable {
    case home, plans, times, log, more

    public var isFixed: Bool { self == .home || self == .more }
}

/// Welche Seiten in welcher Reihenfolge zwischen „Startseite“ und „Mehr“ stehen.
public struct TabLayout: Equatable, Sendable {
    public private(set) var pinned: [AppTab]

    public static let standard = TabLayout(pinned: [.plans])

    public init(pinned: [AppTab]) {
        var seen = Set<AppTab>()
        self.pinned = pinned.filter { !$0.isFixed && seen.insert($0).inserted }
    }

    /// Gespeicherter Text, z. B. „plans,log“. Leer heißt: nichts angepinnt. Unbekanntes wird übergangen.
    public init(saved: String) {
        self.init(pinned: saved.split(whereSeparator: { ",\n ".contains($0) }).compactMap { AppTab(rawValue: String($0)) })
    }

    public var saved: String { pinned.map(\.rawValue).joined(separator: ",") }
    /// „Mehr“ fällt weg, sobald alle Seiten in der Leiste liegen.
    public var bar: [AppTab] { [.home] + pinned + (unpinned.isEmpty ? [] : [.more]) }
    public var unpinned: [AppTab] { AppTab.allCases.filter { !$0.isFixed && !pinned.contains($0) } }

    public func contains(_ tab: AppTab) -> Bool { bar.contains(tab) }

    public mutating func pin(_ tab: AppTab) {
        if !tab.isFixed, !contains(tab) { pinned.append(tab) }
    }

    public mutating func unpin(_ tab: AppTab) { pinned.removeAll { $0 == tab } }

    public func canMove(_ tab: AppTab, by step: Int) -> Bool {
        pinned.firstIndex(of: tab).map { pinned.indices.contains($0 + step) } ?? false
    }

    public mutating func move(_ tab: AppTab, by step: Int) {
        guard canMove(tab, by: step), let i = pinned.firstIndex(of: tab) else { return }
        pinned.swapAt(i, i + step)
    }
}
