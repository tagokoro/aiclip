English | [日本語](picker.ja.md)

# Picker

## Purpose

From any app, the hotkey (⌥V by default) opens the history; the user picks an item by its one-sentence description and pastes it right away.

<img src="../images/picker-en.png" width="560" alt="The ⌥V popup">

## Behavior

### Layout

From top to bottom: a search field, one line per item showing its description, and the content of the selected item only.

- The icon on the left of a row shows the destination (terminal, file, browser, app, message).
- Strings listed in `placeholders` are highlighted in the content, so the user can see what to replace.
- Items without a description show their title.

### Controls

| Action | Result |
|---|---|
| Typing | Search ([History store](history-store.md#search)) |
| ↑↓, hovering | Select (the selected row expands) |
| Enter, click | Copy to the clipboard and send ⌘V to the front app |
| ⌘Enter | Copy only |
| esc, switching apps | Close |
| ⌘, or the gear button | Open settings |

Without the Accessibility permission, Enter only copies, and the footer says so.

### Position

Chosen in settings.

- **Near the text cursor** (default): the cursor position comes from the Accessibility API; the popup opens below it, or above when there's no room. Falls back to the mouse when the position is unknown.
- **Near the mouse**
- **Center of the screen** the mouse is on

### Display settings

How many items to show (default 100), whether to show only what the AI saved (`mcp` and `hook`), what a closed row shows (description only / kind on the right / a line below with kind, lines, time, destination), row density, and appearance.

## Hotkey

- One system-wide shortcut, registered with Carbon's `RegisterEventHotKey`.
- Users change it in settings or onboarding by clicking the field and pressing keys. No restart needed.
- A combination must include ⌘, ⌥, or ⌃ (⇧ alone collides with typing).
- Common shortcuts such as ⌘C, ⌘V, and ⌘Space are refused: they could be registered, but would break everyday use.
- When another app already holds the combination, the user is told right away and the previous key is restored.
- While recording, the current key is released so the same key can be recorded again. It's restored if the field leaves the screen mid-recording (for example, pressing "Next" in onboarding).
- Key labels follow the current keyboard layout, and show Latin letters even while a Japanese input method is active.

## Pasting

1. The item goes on the clipboard together with a marker type (`com.clipstash.internal`), so the [clipboard watcher](clipboard-watcher.md) doesn't record it again.
2. The item moves to the top of the history.
3. The popup closes, and after a short wait for key input to return to the previous app, ⌘V is sent.

## Design decisions

- **Descriptions in the list, content only for the selected row**: the point is to choose by reading descriptions, so the list gets the full width instead of a two-pane layout.
- **One click pastes**: picking with the mouse shouldn't take a select step and a paste step.
- **Paste by sending ⌘V**: works the same in every app without app-specific input methods. This is why the Accessibility permission is needed.

## Code

- `Sources/ClipStashApp/Picker.swift`: panel, list, keyboard handling, position
- `Sources/ClipStashApp/ItemPresentation.swift`: icons, the info line, placeholder highlighting, copying to the clipboard
- `Sources/ClipStashApp/Caret.swift`: finding the text cursor and sending ⌘V
- `Sources/ClipStashApp/Hotkey.swift`: key combinations and registration
- `Sources/ClipStashApp/HotkeyRecorder.swift`: the key-recording field

## Tests

There are no automated tests for the UI. Check it by hand as described in [Building and testing](../development/building-and-testing.md#manual-checks).
