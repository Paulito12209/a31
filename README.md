# A31

Private Schichtplan-App fürs iPhone, komplett in Swift. Aushang fotografieren, die eigenen Schichten sind eingetragen.
Dazu Erinnerungen, Arbeitszeiten und ein Logbuch. Kein Konto, kein Server, kein Passwort.

> **Private Notiz, keine offizielle Arbeitszeiterfassung.** Der offizielle Schichtplan bleibt maßgeblich.

## Starten

Voraussetzung: Mac mit **Xcode 26** oder neuer. Die App läuft ab **iOS 18**.

1. `A31.xcodeproj` doppelklicken.
2. Einmalig die Datei `Config/Local.xcconfig` mit deiner Apple-Team-ID anlegen: `DEVELOPMENT_TEAM = DEINE_TEAM_ID`. Sie bleibt nur auf deinem Mac. Das Team nicht in Xcode auswählen, sonst landet die ID im Repo.
3. Oben ein iPhone wählen und auf ▶ drücken.

Die Kamera gibt es nur auf einem echten iPhone. Im Simulator nimmst du „Aus Fotos wählen“.

## Aufbau

| Ordner | Inhalt |
| --- | --- |
| `App/` | Oberfläche (SwiftUI) und alles, was iOS braucht: Kamera, Texterkennung, Mitteilungen, Face ID |
| `Widget/` | Widget „Nächste Schicht“ (klein und breit) und Countdown und laufende Zeiterfassung für Dynamic Island und Sperrbildschirm. Bekommt von der App nur Beginn und Ende der Schichten, das Thema und, wenn eingeschaltet, das Wetter der nächsten 24 Stunden über einen gemeinsamen Ordner auf dem iPhone |
| `Core/` | Logik ohne Oberfläche: Schichten, Zeiten, Plan-Leser, Datenbank, Umzugsdatei. Mit Tests |

Es werden nur Frameworks von Apple benutzt, keine fremden Pakete.

## Tests

In Xcode **⌘U**, oder im Terminal: `cd Core && swift test`

## Daten

- Alles liegt in der App auf dem iPhone: `Documents/SQLite/schichtblick.db` und `Documents/log-images/`.
- Dieselbe Bundle-ID, Datenbank und Ordner wie die frühere Expo-App. Ein Update übernimmt also, was auf dem iPhone liegt.
- Internet nur für das Wetter auf der Startseite, wenn man es einschaltet: ungefährer Standort an Apples WeatherKit. Dafür braucht die App-ID bei Apple „WeatherKit“ (Capabilities und App Services).
- Der Plan wird auf dem iPhone gelesen. Auf aufgehobenen Fotos sind vorher alle Namen außer dem eigenen geschwärzt.
- Bilder lassen sich aus WhatsApp oder Fotos an A31 teilen und dort scannen oder ins Logbuch legen.

### Auf ein anderes iPhone umziehen

Einstellungen → **Auf neues iPhone umziehen** erstellt eine Datei mit der Endung `.a31`.
Sie lässt sich per WhatsApp, AirDrop oder „Dateien“ verschicken. Auf dem neuen iPhone: Datei öffnen → Teilen → **A31**.

Technisch ist es ein ZIP mit `daten.json` und dem Ordner `bilder/`. Beim Einlesen wird nichts gelöscht, gleiche Einträge
werden nicht doppelt angelegt, bei Unterschieden gewinnt der neuere Stand. Die Datei ist **nicht verschlüsselt**.
