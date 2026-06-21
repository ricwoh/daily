# Daily – Ziel

## Vision in einem Satz
Eine native iOS-App als persönlicher täglicher Planer für Rico, die Kalender, To-Dos, Notizen und KI-Briefings in einer cleanen App bündelt – komplett lokal, privat, nur für ihn.

## Was die App können soll
- **Eigener Kalender** in der App (nicht Apple-Kalender ersetzen, sondern ergänzen)
- **Lesezugriff auf iOS-Kalender + Erinnerungen** (über EventKit, mit Berechtigung)
- **To-Dos** für die nächsten Tage eingeben und verwalten
- **Notizen** direkt in der App (Apple-Notizen-API existiert nicht – eigene Lösung)
- **KI-Briefings**: täglicher Plan/Zusammenfassung auf Basis von Kalender + To-Dos
- **Push-Notifications** für Termine + Briefings (sobald bezahlt – mit Free-Account ggf. eingeschränkt)

## Was die App NICHT sein soll
- Kein Telegram-Bot (Form ist falsch für Planer)
- Keine Web-App (App-Form ist Rico wichtig)
- Kein Cloud-Sync mit fremden Servern (Privacy: Daten bleiben lokal)
- Keine komplizierte Notion/Make-Integration wie das alte dailyplanner-Projekt

## Form & Distribution
- **Plattform**: iOS (iPhone + iPad)
- **Sprache**: Swift + SwiftUI
- **IDE**: Xcode auf MacBook (Familie, regelmäßig verfügbar)
- **Verteilung**: NUR persönlich, kein Teilen mit Freunden
- **Apple Account**: Free Apple ID reicht – 7-Tage-Re-Sign-Schleife am Mac
- **Kosten**: 0 € geplant (99 USD/Jahr nur falls TestFlight später nötig)

## Zielgruppe
Eine Person: Rico. Keine generischen Features für andere Nutzer.
