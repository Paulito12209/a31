import Foundation

/// Beginn und Ende eines Tages, z. B. `06:00`–`14:00`. Ende vor Beginn = über Mitternacht.
public struct Slot: Hashable {
    public var start: String
    public var end: String
    public init(start: String, end: String) {
        self.start = start
        self.end = end
    }

    public var range: String { "\(start)–\(end)" }

    public func dates(on day: DayKey) -> (start: Date, end: Date) {
        (Dates.date(day, start), Dates.date(end <= start ? Dates.addDays(day, 1) : day, end))
    }
}

/// Oft gebrauchte Schicht zum schnellen Eintragen.
public struct ShiftTemplate: Identifiable, Hashable {
    public var id: String
    public var label: String
    public var slot: Slot
    public init(id: String, label: String, slot: Slot) {
        self.id = id
        self.label = label
        self.slot = slot
    }

    /// Bei gleichnamigen Vorlagen mit Beginn, z. B. „Spät 13:15“.
    public func title(among all: [ShiftTemplate]) -> String {
        let key = label.trimmingCharacters(in: .whitespaces).lowercased()
        let twins = all.filter { $0.label.trimmingCharacters(in: .whitespaces).lowercased() == key }
        return twins.count > 1 ? "\(label) \(slot.start)" : label
    }

    public static func validate(label: String, slot: Slot) -> String? {
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "Bitte einen Namen eingeben (z. B. Früh)." }
        if name.count > 20 { return "Der Name darf höchstens 20 Zeichen lang sein." }
        if slot.start == slot.end { return "Beginn und Ende sind gleich." }
        return nil
    }
}
