Native iOS-App in Swift und SwiftUI, ab iOS 18, nur iPhone, nur Hochformat, Oberfläche auf Deutsch.

## Grundsätze

- **Alles lokal.** Kein Server, kein Konto, keine Netzwerkaufrufe, keine Tracking- oder Analyse-SDKs. Einzige Ausnahme: das Wetter auf der Startseite (`WeatherCenter`, Apples WeatherKit). Standardmäßig aus, nur ungefährer Standort, höchstens einmal pro Stunde, Ort nie speichern; das Widget lädt nie selbst, es bekommt die nächsten 24 Stunden ohne Ort von der App (`SharedWeather`). Hinweis „Apple Weather“ bleibt sichtbar.
- Nur Frameworks von Apple. Neue Pakete erst nach Rückfrage.
- Erkannte Namen vom Schichtplan nie speichern, protokollieren oder senden. Plan-Fotos zeigen die Namensspalte immer geschwärzt, nur der eigene Name bleibt frei; das Foto ohne Balken liegt getrennt in `PlanOriginals` (Dateischutz, nie im Backup oder in der Umzugsdatei) und wird nur nach Face ID oder Code eingeblendet. Geteilte Pläne im Logbuch werden ebenso geschwärzt, außer der Nutzer hat die Namen am Auge eingeschaltet (dann mit Hinweis).
- Bundle-ID `app.a31.pilot`, Datenbankpfad `Documents/SQLite/schichtblick.db` und Ordner `log-images` nicht ändern, sonst verlieren Nutzer ihre Daten.
- Datenbank nur mit einer neuen Migration am Ende von `Core/Sources/A31Core/Schema.swift` erweitern. Vorhandene nie ändern.
- Neue Daten auch in `Backup.swift` aufnehmen, sonst fehlen sie beim Umzug auf ein neues iPhone.
- Die Rückfrage vor jeder Zeiterfassung bleibt.
- Logik gehört nach `Core/` und bekommt einen Test. `App/` enthält Oberfläche und iOS-Dienste.
- Farben, Schriften und Bausteine nur aus `App/Design/`.
- Funktionen, die es erst nach iOS 18 gibt, mit `#available` absichern.

## Befehle

```bash
cd Core && swift test                                  # Logik testen
xcodebuild -project A31.xcodeproj -scheme A31 \
  -destination 'generic/platform=iOS Simulator' build  # App bauen, ohne Signatur
scripts/install.sh                                     # bauen und auf alle erreichbaren iPhones installieren
```

Tests und Build müssen vor „fertig“ laufen. Danach läuft nach **jeder fertigen Änderung** `scripts/install.sh`.
Das Skript installiert über die vorhandene App, die Daten bleiben. Schlägt das fehl: die App **nie löschen**, sondern nachfragen.
Nichts zu TestFlight oder in den App Store hochladen, außer der Nutzer verlangt es ausdrücklich. Neue Dateien unter `App/` nimmt Xcode von selbst auf.

## Arbeitsweise im Projekt (Git)

- Es gibt nur **einen Zweig: `main`**. Keine Feature-Zweige, keine Worktrees, keine Pull Requests.
- Lokal (MacBook erreichbar): direkt im Projektordner auf `main` arbeiten und committen. In T3 Code den Thread im **Projektordner** („Local“) starten, nicht in einem neuen Worktree.
- Pushen (`git push origin main`) nur nach ausdrücklichem Ja des Nutzers.
- Nur wenn das MacBook nicht erreichbar ist (unterwegs/Cloud-Sitzung): kurzer Zweig oder Cloud-Sitzung ist erlaubt. Danach sofort per Fast-Forward nach `main` übernehmen und den Zweig löschen, damit nichts liegen bleibt.
- Aufräumen nach jeder Aufgabe: `git branch` und `git worktree list` müssen nur `main` zeigen.
