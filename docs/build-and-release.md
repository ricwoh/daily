# Build and installation workflow (without a Mac)

Without a Mac: GitHub Actions builds the app, SideStore installs it on the iPhone.

## Process

1. Change the code in `daily-swift/Daily.swiftpm` (branch + PR against `main`).
2. PR: the workflow **iOS Release** builds the app only as a test (no publication).
3. Merge into `main`: the workflow builds `Daily.ipa` (unsigned), creates a
   GitHub release `v1.0.<run number>` and updates `sidestore/source.json`.
4. SideStore on the iPhone shows the update.

## Important URLs

| What | URL |
|---|---|
| SideStore source | `https://raw.githubusercontent.com/ricwoh/daily/main/sidestore/source.json` |
| Releases | https://github.com/ricwoh/daily/releases |
| Actions | https://github.com/ricwoh/daily/actions |

## Files

- `.github/workflows/ios-release.yml`: build (`build-unsigned`, macOS 26 Intel) and
  publication (`publish-sidestore`, Linux).
- `.github/workflows/swift.yml`: fast syntax check on Linux on every push.
- `scripts/update_source.py`: writes `sidestore/source.json` from the
  Info.plist of the built app.
- `sidestore/source.json`: written only by the workflow, not by hand.

## Decisions

- **Repo public** (2026-12-20): release downloads without login, macOS minutes free.
- **No XcodeGen**: `Daily.swiftpm` (Swift Playgrounds package) builds directly with
  `xcodebuild -scheme Daily`. The iPad with Swift Playgrounds stays usable.
- **Bundle ID** `com.ricwoh.daily` in `Package.swift`. SideStore appends the team ID when
  signing, so the installed app has a different ID.
- **Version**: base `displayVersion` from `Package.swift` + run number of the
  workflow, e.g. `1.0.7` (build `7`). The Info.plist is patched after the build,
  which also adds `NSCalendarsFullAccessUsageDescription` and
  `NSRemindersFullAccessUsageDescription` (Package.swift cannot do these).
- **Runner** `macos-26-intel` (x64): the Arm64 Macs (`macos-26`, `macos-15`) were not assigned several times in December 2026 because of a capacity shortage. Intel is a separate pool, also free for public repos.
- **Trigger**: only on changes under `daily-swift/`, to the workflow or to the
  source script. Documentation changes do not build.

## Limits of the free Apple ID

- Apps run for 7 days. SideStore renews them itself when it regularly runs with
  Wi-Fi and an active LocalDevVPN.
- At most 3 sideloaded apps (SideStore counts as one).
- Not available: remote push, iCloud/CloudKit, Sign in with Apple, App Groups
  and others. Local notifications work. Do not build in features that
  need these entitlements.
- A later switch to TestFlight changes the bundle ID. Local data does not
  move along, so plan export/import.

## Later: TestFlight

Next to `build-unsigned`, add a job `build-signed-testflight`:
certificate and provisioning profile as secrets, `xcodebuild archive` +
`-exportArchive`, upload with `xcrun altool` or fastlane. The app code does not
change.

## One-time setup on the iPhone (from an Arch Linux computer)

A second Apple ID only for SideStore/iloader, the main ID stays signed in on the iPhone.

```
sudo pacman -S --needed usbmuxd fuse2
sudo systemctl start usbmuxd
curl -LO https://github.com/nab138/iloader/releases/latest/download/iloader-linux-amd64.AppImage
chmod +x iloader-linux-amd64.AppImage && ./iloader-linux-amd64.AppImage
```

Alternative: AUR `iloader-bin`. Then install SideStore in iloader with the second Apple ID,
turn on developer mode on the iPhone, get LocalDevVPN from
the App Store, and add the source above in SideStore.
Docs: https://docs.sidestore.io/docs/installation/prerequisites

## Troubleshooting the build

- Logs: Actions > iOS Release > open the run. On errors the complete
  `xcodebuild.log` is attached to the run as an artifact.
- Claude sessions read logs with `gh api repos/ricwoh/daily/actions/runs/...`.
