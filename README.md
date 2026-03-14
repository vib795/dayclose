# DayClose

macOS menu bar app that syncs with Apple Reminders and sends a nightly digest before bedtime. All data is stored locally and encrypted — nothing leaves your Mac.

## Features

- Syncs with Apple Reminders (read + write)
- Evening notification before your bedtime with unfinished tasks
- Today / Unfinished / Completed tabs
- AES-GCM encrypted local storage
- Zero network requests — no accounts, no cloud

## Requirements

- macOS 13 Ventura or later
- Apple Reminders access (prompted on first launch)

## Install

1. Download `DayClose-1.0.0.dmg` from [Releases](../../releases)
2. Open the DMG and drag DayClose to Applications
3. macOS will block it on first launch (unsigned app). Remove the Gatekeeper flag with:

   ```
   xattr -dr com.apple.quarantine /Applications/DayClose.app
   ```

4. Open DayClose from Applications — it appears in your menu bar

## Privacy

| Guarantee | How |
|---|---|
| No network requests | ATS fully locked in Info.plist; zero URLSession; no third-party SDKs |
| Encrypted at rest | Core Data with `NSFileProtectionComplete` + AES-GCM on title/notes |
| Keys safe | Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` |
| No backup leaks | Store URL `.isExcludedFromBackup = true` |
| No analytics | MetricKit only (aggregated by Apple, no raw data to anyone) |
| HealthKit minimal | Read-only sleep type; raw samples never stored |

## Building from Source

Requires Xcode 15+ and a free Apple ID.

1. Open `DayClose/DayClose.xcodeproj` in Xcode
2. Set your Team under Signing & Capabilities
3. **Product → Run** to build and run locally

To produce a `.dmg` for distribution:

```bash
# 1. In Xcode: Product → Archive → Distribute App → Copy App
#    Export to: ~/Desktop/DayClose-export/
# 2. Then run:
./scripts/build-dmg.sh
```

## Tech Stack

Zero external dependencies — Apple frameworks only:

- `SwiftUI` + `AppKit` — UI and menu bar
- `EventKit` — Apple Reminders sync
- `HealthKit` — Sleep data (Apple Silicon only, optional)
- `UserNotifications` — Local notifications
- `CoreData` — Local persistence
- `CryptoKit` — AES-GCM encryption
- `Security` — Keychain
