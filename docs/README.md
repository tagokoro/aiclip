English | [日本語](README.ja.md)

# ClipStash developer documentation

For installing and using the app, see the [README](../README.md).

## Big picture

- [Architecture](architecture.md): components, data flow, major design decisions

## Features

| Document | What it covers |
|---|---|
| [Saving rules](features/saving-rules.md) | What the AI saves and what it doesn't (the source of truth for `Guidelines.swift`) |
| [MCP server](features/mcp-server.md) | `clipstash mcp`: the `save_to_clipboard` and `list_clipboard` tools |
| [Claude Code hooks](features/claude-code-hooks.md) | SessionStart (passes the rules) and Stop (saves what the AI forgot) |
| [History store](features/history-store.md) | SQLite storage, duplicates, search, limits, sharing between processes |
| [Picker](features/picker.md) | The ⌥V popup, the hotkey, pasting into the front app |
| [Clipboard watcher](features/clipboard-watcher.md) | Recording what the user copies by hand |
| [Integrations](features/integrations.md) | Registering with Claude Code, Claude Desktop, Cursor, VS Code |
| [App windows](features/app-windows.md) | Menu bar, history window, settings, onboarding, updates |
| [Migration from previous names](features/migration.md) | Carrying history, settings, and registrations over after a rename |

## Development

| Document | What it covers |
|---|---|
| [Building and testing](development/building-and-testing.md) | Requirements, building the app, tests, manual checks |
| [Evaluating the saving rules](development/evaluation.md) | Measuring the AI with `eval/run.sh` |
| [Localization](development/localization.md) | On-screen strings in Japanese and English |
| [Releasing](development/releasing.md) | Signing, DMG, Sparkle, CI |
| [Documentation rules](development/documentation.md) | Where documents go and how to write them |
