# Build- und Installations-Workflow (ohne Mac)

Rico hat keinen Mac. Die App wird von GitHub Actions gebaut und per SideStore
auf dem iPhone installiert. Diese Datei ist die Referenz für spätere Sessions.

## Ablauf

1. Änderung am Code in `daily-swift/Daily.swiftpm` (Branch + PR auf `main`).
2. PR: Workflow **iOS Release** baut die App nur zum Test (keine Veröffentlichung).
3. Merge auf `main`: Workflow baut `Daily.ipa` (unsigniert), erstellt ein
   GitHub Release `v1.0.<Laufnummer>` und aktualisiert `sidestore/source.json`.
4. SideStore am iPhone zeigt das Update an.

## Wichtige URLs

| Was | URL |
|---|---|
| SideStore-Quelle | `https://raw.githubusercontent.com/ricwoh/daily/main/sidestore/source.json` |
| Releases | https://github.com/ricwoh/daily/releases |
| Actions | https://github.com/ricwoh/daily/actions |

## Dateien

- `.github/workflows/ios-release.yml`: Build (`build-unsigned`, macOS 26 Intel) und
  Veröffentlichung (`publish-sidestore`, Linux).
- `.github/workflows/swift.yml`: schneller Syntax-Check auf Linux bei jedem Push.
- `scripts/update_source.py`: schreibt `sidestore/source.json` aus der
  Info.plist der gebauten App.
- `sidestore/source.json`: wird nur vom Workflow geschrieben, nicht von Hand.

## Entscheidungen

- **Repo öffentlich** (20.12.2026): Release-Downloads ohne Login, macOS-Minuten kostenlos.
- **Kein XcodeGen**: `Daily.swiftpm` (Swift-Playgrounds-Paket) baut direkt mit
  `xcodebuild -scheme Daily`. Das iPad mit Swift Playgrounds bleibt nutzbar.
- **Bundle-ID** `com.ricwoh.daily` in `Package.swift`. SideStore hängt beim
  Signieren die Team-ID an, die installierte App hat also eine andere ID.
- **Version**: Basis `displayVersion` aus `Package.swift` + Laufnummer des
  Workflows, z. B. `1.0.7` (Build `7`). Die Info.plist wird nach dem Build gepatcht,
  dabei werden auch `NSCalendarsFullAccessUsageDescription` und
  `NSRemindersFullAccessUsageDescription` ergänzt (Package.swift kann die nicht).
- **Runner** `macos-26-intel` (x64): Die Arm64-Macs (`macos-26`, `macos-15`) wurden im Dezember 2026 mehrfach wegen Kapazitätsengpass nicht zugeteilt. Intel ist ein eigener Pool, für öffentliche Repos ebenfalls kostenlos.
- **Auslöser**: nur bei Änderungen unter `daily-swift/`, am Workflow oder am
  Quellen-Skript. Doku-Änderungen bauen nicht.

## Grenzen der kostenlosen Apple-ID

- Apps laufen 7 Tage. SideStore erneuert selbst, wenn es regelmäßig mit
  WLAN und aktiver LocalDevVPN läuft.
- Höchstens 3 sideloaded Apps (SideStore zählt mit).
- Nicht verfügbar: Remote-Push, iCloud/CloudKit, Sign in with Apple, App Groups
  u. a. Lokale Benachrichtigungen funktionieren. Keine Features einbauen, die
  diese Entitlements brauchen.
- Beim späteren Wechsel auf TestFlight ändert sich die Bundle-ID. Lokale Daten
  wandern nicht mit, deshalb Export/Import einplanen.

## Später: TestFlight

Neben `build-unsigned` einen Job `build-signed-testflight` stellen:
Zertifikat und Provisioning-Profil als Secrets, `xcodebuild archive` +
`-exportArchive`, Upload per `xcrun altool` oder fastlane. Der App-Code ändert
sich nicht.

## Einmalige Einrichtung am iPhone (Arch-Laptop)

Zweite Apple-ID nur für SideStore/iloader, am iPhone bleibt die Haupt-ID angemeldet.

```
sudo pacman -S --needed usbmuxd fuse2
sudo systemctl start usbmuxd
curl -LO https://github.com/nab138/iloader/releases/latest/download/iloader-linux-amd64.AppImage
chmod +x iloader-linux-amd64.AppImage && ./iloader-linux-amd64.AppImage
```

Alternative: AUR `iloader-bin`. Danach in iloader mit der zweiten Apple-ID
SideStore installieren, am iPhone Entwicklermodus einschalten, LocalDevVPN aus
dem App Store, in SideStore die Quelle oben hinzufügen.
Doku: https://docs.sidestore.io/docs/installation/prerequisites

## Fehlersuche Build

- Logs: Actions > iOS Release > Lauf öffnen. Bei Fehlern liegt das komplette
  `xcodebuild.log` als Artefakt am Lauf.
- Claude-Sessions lesen Logs per `gh api repos/ricwoh/daily/actions/runs/...`.
