## DayClose 1.0.0

macOS menu bar app that syncs with Apple Reminders and sends an evening digest notification before bedtime. All data stays on your Mac — no accounts, no cloud.

### Features
- Syncs with Apple Reminders (read + write)
- Evening notification before your bedtime with unfinished tasks
- Today / Unfinished / Completed tabs
- AES-GCM encrypted local storage

### Install

1. Download `DayClose-1.0.0.dmg` below
2. Open the DMG and drag DayClose to Applications
3. On first launch, macOS will block it (Gatekeeper). Remove the flag with:

```
xattr -dr com.apple.quarantine /Applications/DayClose.app
```

4. Open DayClose from Applications — it appears in your menu bar

### Requirements
- macOS 13.0 Ventura or later
- Apple Reminders access (prompted on first launch)
