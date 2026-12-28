/// Einträge eines Tages oder einer Woche, für Listen mit Überschriften.
public struct DateGroup<Item>: Identifiable {
    public let id: DayKey
    public let items: [Item]

    /// Gruppen nach Datum sortiert, innerhalb bleibt die Reihenfolge von `items`.
    public static func by(_ items: [Item], oldestFirst: Bool = false, key: (Item) -> DayKey) -> [DateGroup] {
        Dictionary(grouping: items, by: key).map { DateGroup(id: $0.key, items: $0.value) }.sorted { oldestFirst ? $0.id < $1.id : $0.id > $1.id }
    }
}
