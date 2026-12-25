# Daily

Personal day planner as a native app for iPhone and iPad: day plan, calendar,
tasks, notes and a short daily briefing. The data stays on the device.

## Install (iPhone)

Add this source in SideStore:
`https://raw.githubusercontent.com/ricwoh/daily/main/sidestore/source.json`

Setup and limits: [docs/build-and-release.md](docs/build-and-release.md).

## Start from the code (iPad)

Clone the repo in Working Copy, tap `daily-swift/Daily.swiftpm` in the Files app,
it opens in Swift Playgrounds. Pull before working, commit and push afterwards.

## Structure

```
daily-swift/Daily.swiftpm/   the app
docs/                        documentation (entry point for agents: AGENTS.md)
scripts/, sidestore/         release and SideStore source
```
