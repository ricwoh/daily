# Daily – 7-Tage-MVP-Plan (Entwurf, morgen verfeinern)

Ziel: Lauffähige App auf Ricos iPhone nach 7 Tagen, Kern-Funktionen drin, Polish kommt später.

## Tag 0 – Vorbereitung (morgen früh)
- [ ] Brainstorming abschließen, MVP-Scope final festziehen
- [ ] Xcode installieren auf MacBook (~15 GB Download)
- [ ] Apple ID anlegen / einrichten in Xcode
- [ ] Erstes "Hello World"-Projekt → auf iPhone deployen → Setup verifizieren
- [ ] Git-Repo anlegen, GitHub-Remote (privat)

## Tag 1 – Grundgerüst
- [ ] Xcode-Projekt richtig anlegen (SwiftUI, iOS 17+)
- [ ] App-Struktur: TabView mit 3-4 Tabs (Heute, To-Dos, Notizen, Einstellungen)
- [ ] Datenmodell skizzieren (SwiftData)
- [ ] Mock-Daten anzeigen, damit UI was zu rendern hat

## Tag 2 – To-Dos
- [ ] To-Do-Model in SwiftData
- [ ] Liste mit Hinzufügen/Löschen/Abhaken
- [ ] Datum + Priorität pro To-Do
- [ ] Persistenz testen (App neu starten, Daten noch da)

## Tag 3 – Eigener Kalender
- [ ] Eigener Event-Datentyp
- [ ] Tagesansicht
- [ ] Event hinzufügen (Sheet/Form)
- [ ] Event löschen/bearbeiten

## Tag 4 – iOS-Kalender lesen
- [ ] EventKit-Permission anfragen
- [ ] iOS-Kalender-Events der nächsten 7 Tage abrufen
- [ ] In der Tagesansicht zusammen mit eigenen Events anzeigen
- [ ] Visuell unterscheiden (Farbe/Icon)

## Tag 5 – Notizen
- [ ] Notiz-Datentyp (Titel, Body, Datum)
- [ ] Liste + Detail-View
- [ ] Markdown-Anzeige optional
- [ ] Suche

## Tag 6 – KI-Briefing
- [ ] API-Key sicher speichern (Keychain, NICHT im Code)
- [ ] OpenAI/Claude API einbinden
- [ ] Prompt zusammenbauen aus heutigen Events + To-Dos
- [ ] "Briefing"-Button → Antwort anzeigen
- [ ] Caching, damit nicht bei jedem App-Start neu gefragt wird

## Tag 7 – Polish + Testen
- [ ] Edge Cases (leere Liste, keine Berechtigung, kein Internet)
- [ ] App-Icon
- [ ] Akzentfarbe + Konsistenz
- [ ] Auf iPhone + iPad einmal komplett durchklicken
- [ ] STATUS.md aktualisieren, was läuft / was nicht

## Realismus-Check
- 7 Tage à 2-3 h reichen für MVP, aber NUR wenn:
  - Scope klein bleibt (kein Featurecreep)
  - Pro Tag wirklich am Mac gearbeitet wird
  - Bei Blockern schnell gefragt wird statt 3 h zu googeln
- Falls KI-Briefing zu komplex → auf Tag 8+ verschieben, MVP ohne KI ist auch ok

## Nach Tag 7
- Re-Sign-Reminder alle 7 Tage (Kalender-Eintrag!)
- Iterativ: Erweiterungen aus IDEEN.md picken
- Falls App täglich wirklich genutzt wird → 99 USD Apple Developer überlegen für TestFlight (kein 7-Tage-Re-Sign mehr)
