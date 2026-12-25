# Daily

Native Planer-App für iPhone und iPad (Swift + SwiftUI, Swift-Playgrounds-Paket).
**Das Repo ist öffentlich.**

## Bauen und Testen

- Kein lokaler Build: auf Linux fehlt das Apple-SDK.
- Syntax-Check (wenn `swiftc` da ist): `swiftc -parse daily-swift/Daily.swiftpm/*.swift`.
  Er läuft auch bei jedem Push auf GitHub (`swift.yml`).
- Echter Build: Pull Request auf `main` (`ios-release.yml`). Ein `verify` und Tests gibt es nicht.
- Ob etwas funktioniert, zeigt erst der Test am Gerät. Ungetestetes so benennen.

## Harte Regeln

- **Ein Push auf `main` mit Änderungen unter `daily-swift/`, an `ios-release.yml` oder
  `scripts/update_source.py` veröffentlicht sofort ein Release.** App-Code deshalb über
  Branch + Pull Request, erst bei grünem Build mergen. Änderungen ohne Release-Absicht an
  diesen Pfaden: `[skip ci]` in die Commit-Nachricht.
- Nichts Privates in Dateien, Beispieldaten, Issues oder Commits. Nutzerdaten gehören nie ins Repo.
- Swift-Dateien liegen direkt neben `Package.swift`, **kein** `Sources/`-Ordner
  (sonst zeigt Swift Playgrounds sie nicht an).
- `Package.swift` pflegt Swift Playgrounds. Bei Handänderungen steht `capabilities:` in
  `.iOSApplication(...)` **nach** `supportedInterfaceOrientations:`.
- Die App läuft ab iOS 18. Neuere Funktionen (Apple Intelligence) sind nur Zugabe mit Fallback.
- Keine Funktionen, die ein bezahltes Apple-Entwicklerkonto brauchen (iCloud, Remote-Push, App Groups).
- `sidestore/source.json` schreibt nur der Workflow.

## Wegweiser

| Frage | Datei |
|---|---|
| Ziel und Abgrenzung | `docs/agents/GOAL.md` |
| Stand und Übergabe | `docs/agents/STATUS.md` |
| Aufbau, Entscheidungen, Stolperfallen | `docs/agents/PROJECT.md` |
| Build, Release, Installation | `docs/build-and-release.md` |
| Aufgaben | GitHub-Issues |
