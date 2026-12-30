import SwiftUI

/// Kurze Anleitung: ein Gedanke pro Zeile.
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss

    private let sections: [(String, [(String, String, String)])] = [
        ("Schichtplan", [
            ("camera.viewfinder", "Plan scannen", "Aushang fotografieren oder ein Foto auswählen. Der runde Kamera-Knopf auf der Karte startet gleich die Kamera. Die App findet deine Zeile, du prüfst kurz und übernimmst deine Schichten."),
            ("person.text.rectangle", "Falscher Name?", "Der Name muss so klingen wie im Plan. Du änderst ihn in den Einstellungen. Oder du tippst nach dem Scannen deine Zeile selbst an."),
            ("photo", "Schichtpläne", "Das Foto kannst du aufheben. Du findest es unter „Schichtpläne“. Alle Namen außer deinem sind verdeckt, mit dem Auge blendest du sie ein."),
            ("square.and.arrow.up", "Bild aus WhatsApp", "Bild öffnen, teilen und A31 wählen. Dann entscheidest du: als Plan scannen oder ins Logbuch."),
        ]),
        ("Startseite", [
            ("hand.draw", "Blättern", "Oben bei der Uhrzeit wischen: ein Tag. Wochenleiste wischen: eine Woche. „Startseite“ unten antippen: zurück zu heute."),
            ("circle.grid.2x1", "Punkte unter den Tagen", "Voller Punkt: Schicht. Heller Kreis: Eintrag im Logbuch."),
            ("pencil", "Stimmt nicht?", "Stift rechts über der Woche: Zeit ändern, frei oder krank eintragen. Dein Eintrag gilt vor dem Plan."),
        ]),
        ("Einstellungen", [
            ("gearshape", "Von oben ziehen", "Auf jeder Hauptseite ganz oben kräftig nach unten ziehen, bis es klickt. Oder das Zahnrad antippen."),
        ]),
        ("Leiste unten", [
            ("plus", "Plus", "Legt an, was zur offenen Seite passt: Schicht, Plan, Zeiten oder Eintrag im Logbuch."),
            ("square.grid.2x2", "Mehr", "Hier liegen Zeiterfassung, Logbuch und alles, was nicht in der Leiste steht."),
            ("pin", "Anpinnen", "Unter „Mehr“ auf die Stecknadel tippen: Die Seite kommt in die Leiste oder wieder heraus. Lange drücken: Reihenfolge ändern."),
        ]),
        ("Arbeiten", [
            ("play.fill", "Zeiterfassung", "Auf der Startseite oder unter „Zeiterfassung“ starten, pausieren, fortsetzen und beenden. Vergessen? Unter „Zeiterfassung“ mit dem Plus neben der Leiste nachtragen."),
            ("bell", "Erinnerung", "In den Einstellungen: wie lange vorher, auf Wunsch auch bei „Nicht stören“."),
        ]),
        ("Deine Daten", [
            ("book.closed", "Logbuch", "Notizen, Checklisten und Fotos für dich. Lange drücken zum Löschen."),
            ("iphone.and.arrow.forward", "Neues iPhone", "Einstellungen → „Auf neues iPhone umziehen“. Datei zum Beispiel per WhatsApp an dich senden, dort öffnen und mit A31 teilen."),
        ]),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sections, id: \.0) { title, steps in
                        SectionHeader(title: title).padding(.top, 8)
                        ForEach(steps, id: \.1) { icon, name, text in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.text)
                                    .frame(width: 46, height: 46).background(Theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(name).font(.app(16, .bold)).foregroundStyle(Theme.text)
                                    Text(text).font(.app(15)).foregroundStyle(Theme.muted)
                                }
                            }
                            .card(padding: 14)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(Theme.screenPadding)
            }
            .sheetTitle("So geht’s", onDone: { dismiss() })
        }
    }
}
