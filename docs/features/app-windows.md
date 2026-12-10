English | [日本語](app-windows.ja.md)

# App windows

The menu bar app's windows other than the popup. For the popup, see [Picker](picker.md).

## Menu bar

The app has no Dock icon (`LSUIElement`). The menu bar icon opens: the history popup, the history window, settings, check for updates, redo setup, and quit.

The menu bar icon is a template image (`MenuBarIcon.png`), so macOS draws it black or white to match the menu bar. When it's missing (for example under `swift run`), a system symbol is used.

Opening the app again while it runs shows settings, so the user can tell it opened even when the menu bar icon is hidden behind the notch.

## History window

A list with search on the left and the selected item's details on the right. Items can be copied, pinned, and deleted. `risk: destructive` items get a red mark and a warning; items with `placeholders` list what to replace. When the CLI writes, the window refreshes on the [history store](history-store.md) notification.

## Settings

Opened from the popup's gear button, ⌘,, or the menu.

| Tab | Contents |
|---|---|
| General | Hotkey, launch at login (`SMAppService`) |
| Display | Number of items in the popup, what a row shows, density, appearance, position |
| Privacy | Also record things you copy yourself (labeled not recommended; turning it off deletes recorded ones, see [Clipboard watcher](clipboard-watcher.md)), apps not to record (only usable while recording) |
| History | How many items and how long to keep them, how long to keep hand copies (default 1 day), deleting history (optionally keeping pinned items) |
| Integrations | Connect or disconnect each AI tool ([Integrations](integrations.md)) |
| Updates | Check automatically, install automatically, check now |

Settings are stored in UserDefaults (domain `com.clipstash.app`). The CLI reads the item limit and retention period too, so the app and the CLI share the domain.

## Onboarding

Shown on first launch, and again from "Redo setup" in the menu.

<img src="../images/onboarding-en.png" width="480" alt="The first step of onboarding">

1. **Accessibility permission**: a button that opens System Settings, and whether it's granted. "Later" skips it.
2. **Hotkey**: the same field as in settings.
3. **Connect AI tools**: tools that look installed are pre-checked. If connecting a tool fails, the screen stays open so the user can fix it.

## Updates

Automatic updates use Sparkle 2. They run only when `Info.plist` has `SUFeedURL` (an app built with `scripts/bundle.sh`), not under `swift run`. How updates are published is in [Releasing](../development/releasing.md).

## Language

Japanese and English. Other system languages get English. See [Localization](../development/localization.md).

## Code

- `Sources/ClipStashApp/AppDelegate.swift`: launch, menu, windows, receiving notifications, updates
- `Sources/ClipStashApp/HistoryView.swift`
- `Sources/ClipStashApp/SettingsView.swift`, `Sources/ClipStashApp/Settings.swift`
- `Sources/ClipStashApp/OnboardingView.swift`

## Launch arguments (for development)

| Argument | Effect |
|---|---|
| `--onboarding` | Show onboarding |
| `--show-picker` | Show the popup |
| `--history` | Show the history window |
| `--settings` | Show settings |

UserDefaults values can be overridden with arguments too (e.g. `-pickerPosition center -AppleLanguages '(en)'`). Useful for screenshots.
