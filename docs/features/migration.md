English | [日本語](migration.ja.md)

# Migration from previous names

## Purpose

Renaming the app changes the storage folder, the settings domain (bundle ID), and the server name registered with AI tools. This carries a user's history, settings, and registrations over on the first launch after a rename.

## Previous names

Previous names live only in `Sources/ClipCore/PreviousName.swift`, newest first. No other code mentions them.

| Kind | Values (newest first) |
|---|---|
| History folder (under `~/Library/Application Support`) | `aiclip`, `Paste Proxy`, `AI Clipboard` |
| Settings domain | `com.aiclip.app`, `com.pasteproxy.app`, `com.aiclipboard.app` |
| MCP server name | `aiclip`, `pasteproxy`, `ai-clipboard` |
| Bundled CLI name (appears in Claude Code hook commands) | `aiclip` |
| First prototype (Python) storage | `~/.ai-clipboard` |

## What is carried over

| What | When | How |
|---|---|---|
| History | First time the storage folder is opened (`Store.defaultDirectory`) | If the new folder doesn't exist, the folder with the newest previous name is moved as a whole |
| Settings | First time the app reads its settings | Values from previous domains are copied only into keys that have no value yet; values under the new name win. Once only |
| AI tool registrations | App launch | Tools registered under a previous name are registered again under the new name (the old entry is removed). Claude Code hooks whose command uses a previous CLI name are replaced as well |
| Prototype history and hotkey | First app launch | Imports `history.jsonl` and reads the hotkey from `config.json`. Skipped when `CLIPSTASH_HOME` is set |

A new bundle ID looks like a different app to macOS, so users have to grant the Accessibility permission again.

## When renaming

1. Add the current names to the front of each list in `PreviousName` (and to `commandNames` if the CLI name changes).
2. Rename everywhere: display name, app, CLI, MCP server name, bundle ID, environment variables, signing key folder, repository.
3. Update the names in `docs/` and the READMEs.
4. Run `swift test` to check the migration tests.

Never put "Claude" in the name (trademark).

## Code

- `Sources/ClipCore/PreviousName.swift`
- `Sources/ClipCore/Store.swift` (`defaultDirectory`, `importLegacyJSONL`)
- `Sources/ClipStashApp/Settings.swift` (`migrateLegacy`), `Sources/ClipStashApp/AppDelegate.swift` (registering again)

## Tests

- `Tests/ClipCoreTests/PreviousNameTests.swift`: moving the newest folder once, when only the oldest folder exists, copying settings without overwriting
- `Tests/ClipCoreTests/IntegrationsTests.swift`: replacing registrations and hooks under previous names
