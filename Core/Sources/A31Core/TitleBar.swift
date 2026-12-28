/// Kopfzeile eines Blatts: Der Titel steht immer in der Mitte.
public enum TitleBar {
    /// Rand neben dem Knopf, Innenabstand der Knopf-Kapsel, Luft bis zum Titel
    static let edge = 16.0, inset = 16.0, gap = 14.0

    /// Passt ein Knopf mit Text links neben den Titel, ohne ihn aus der Mitte zu schieben? Sonst gibt es ein X.
    public static func fitsLabel(width: Double, title: Double, label: Double) -> Bool {
        (width - title) / 2 >= edge + inset + label + inset + gap
    }
}
