# Daily

Native planner app for iPhone and iPad (Swift + SwiftUI, Swift Playgrounds package).
**The repo is public.**

## Build and test

- No local build: the Apple SDK is missing on Linux.
- Syntax check (when `swiftc` is there): `swiftc -parse daily-swift/Daily.swiftpm/*.swift`.
  It also runs on every push on GitHub (`swift.yml`).
- Real build: pull request against `main` (`ios-release.yml`). There is no `verify` and no tests.
- Only the test on the device shows whether something works. Say so when something is untested.

## Hard rules

- **A push to `main` with changes under `daily-swift/`, to `ios-release.yml` or
  `scripts/update_source.py` publishes a release immediately.** So app code goes through
  branch + pull request, merge only when the build is green. Changes to these paths that are not
  meant to release: `[skip ci]` in the commit message.
- Nothing private in files, sample data, issues or commits. User data never goes into the repo.
- Swift files lie directly next to `Package.swift`, **no** `Sources/` folder
  (otherwise Swift Playgrounds does not show them).
- Swift Playgrounds maintains `Package.swift`. For manual changes, `capabilities:` in
  `.iOSApplication(...)` comes **after** `supportedInterfaceOrientations:`.
- The app runs from iOS 18. Newer features (Apple Intelligence) are only an extra with a fallback.
- No features that need a paid Apple developer account (iCloud, remote push, App Groups).
- Only the workflow writes `sidestore/source.json`.

## Where to look

| Question | File |
|---|---|
| Goal and scope | `docs/agents/GOAL.md` |
| Status and handover | `docs/agents/STATUS.md` |
| Structure, decisions, pitfalls | `docs/agents/PROJECT.md` |
| Build, release, installation | `docs/build-and-release.md` |
| Tasks | GitHub issues |
