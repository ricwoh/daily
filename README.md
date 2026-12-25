# Daily

Persönlicher Tagesplaner als native App für iPhone und iPad: Tagesplan, Kalender,
Aufgaben, Notizen und ein kurzes Tagesbriefing. Die Daten bleiben auf dem Gerät.

## Installieren (iPhone)

In SideStore diese Quelle hinzufügen:
`https://raw.githubusercontent.com/ricwoh/daily/main/sidestore/source.json`

Einrichtung und Grenzen: [docs/build-and-release.md](docs/build-and-release.md).

## Starten aus dem Code (iPad)

Repo in Working Copy klonen, in der Dateien-App `daily-swift/Daily.swiftpm` antippen,
es öffnet sich in Swift Playgrounds. Vor dem Arbeiten pullen, danach committen und pushen.

## Aufbau

```
daily-swift/Daily.swiftpm/   die App
docs/                        Dokumentation (Einstieg für Agenten: AGENTS.md)
scripts/, sidestore/         Release und SideStore-Quelle
```
