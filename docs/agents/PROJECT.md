# Structure and decisions

## Structure (`daily-swift/Daily.swiftpm/`)

| Area | Files |
|---|---|
| Entry point, tabs | `DailyApp`, `RootView`, `Theme` |
| Data | `Models`, `Store`, `Persistence` |
| Views | `TodayView`, `CalendarView`, `TimeboxPrototypeView`, `TasksView`, `NotesView` |
| Quick capture | `QuickCapture`, `CaptureClassifier`, `LanguageTools`, `SmartCapture` |
| Briefing, notifications | `Briefing`, `BriefingCard`, `Notifications` |
| Apple Calendar | `SystemCalendar` |
| Note tags | `TagCompletion`, `TagSuggestions` |

## Decisions

- **Native for iOS/iPadOS only.** Web prototype and Flutter attempt are removed.
- **Rules first, AI as an extra.** Capture and briefing work without a model and
  offline. Apple Intelligence only words or splits things when the device can
  (`canImport`, `@available`, availability check). If the model names a time that is not
  in the facts, its answer is thrown away.
- **Briefing and notes:** only `#heute` (content) and `#briefing` (tone) flow in.
- **No visible "AI was here"** in the interface.
- **Saving** as `daily-data.json` in the app's Documents folder. An unreadable file is
  put aside, not deleted. Weather is not saved.
- **Apple data** is read fresh every time the app opens, never saved or changed.
- **Notifications** are scheduled by the device itself; iOS allows at most 64 scheduled per app.
- **Speech recognition stays Apple Speech** (German, shows text while you speak).
  Desertant Voz rejected: no live text, large download, usage telemetry.
- **Device sync (parked):** if at all, first directly between the devices
  (Multipeer Connectivity). Conflict: the newer entry wins, the older one stays as a copy.
  iCloud does not work with a free Apple ID.

## Pitfalls

- Microphone and speech recognition are **two separate permissions**; ask for both before starting
  the recording, otherwise it runs silent.
- The microphone button has only one gesture. An extra long press swallowed the tap.
- `id` in saved models must be `var`, otherwise loading assigns new IDs.
- Calendar appointments only have a weekday (`day`, 0 = Monday), no date.
- The Info.plist is patched afterwards in the workflow (full-access texts for Calendar and
  Reminders); in Swift Playgrounds this step is missing.
- CI builds with Xcode. Only the iPad shows whether Swift Playgrounds compiles the same.

## Parked ideas

- Quick capture: ask back only on real ambiguity (also with the alternatives from
  speech recognition), read the question aloud (can be switched off), iOS shortcut.
- Routine editor, entering deviations, evening and weekly review, calendar subscriptions (ICS).

## Attempts not taken over (branches on GitHub)

- `cursor/nocturne-daily-design-c688`: new design (PR #14, closed).
- `cursor/variant-a-script-first-9049`: morning briefing by script and splitting long
  recordings into single cards (PR #16, closed).
