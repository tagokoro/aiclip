English | [日本語](architecture.ja.md)

# Architecture

## Purpose

ClipStash keeps a history of the parts of an AI's reply that the user will carry out of the conversation by hand (commands they must run themselves, values for a web console, text they will send), each with a one-sentence description. The user opens the ⌥V popup, picks an item by its description, and pastes it into the current app.

The AI can edit files and run commands on its own, so the clipboard is only needed where it hands something to a place it cannot reach. What gets saved is defined in [Saving rules](features/saving-rules.md).

## Components

One Swift Package with three targets.

| Target | Kind | Role |
|---|---|---|
| `ClipCore` | Library | History model and storage (SQLite), MCP server, hook rules, registering with AI tools, the rules text given to the AI. No UI |
| `clipstash` | CLI | Entry points launched by AI tools (`mcp`, `hook`) and commands for people (`install`, `list`, ...). Bundled inside the app |
| `ClipStashApp` | Menu bar app | Popup, hotkey, clipboard watcher, history window, settings, onboarding, automatic updates |

Users install a single `ClipStash.app`. The CLI lives at `ClipStash.app/Contents/MacOS/clipstash`, and AI tool configs point at that absolute path, so nothing else needs to be installed.

## Data flow

```
 AI tools (Claude Code / Claude Desktop / Cursor / VS Code)
   │ stdio (MCP)                      │ Claude Code hooks
   ▼                                  ▼
 clipstash mcp                        clipstash hook session-start  … gives the AI a summary of the rules
   save_to_clipboard                clipstash hook claude-code    … catches what the AI forgot to save
   │                                  │
   └──────────────┬───────────────────┘
                  ▼
   ~/Library/Application Support/ClipStash/history.sqlite  (WAL)
                  │  notify_post("com.clipstash.changed")
                  ▼
 ClipStashApp ── ⌥V ──▶ popup ── Enter ──▶ clipboard + ⌘V to the front app
   ▲
   └── clipboard watcher (what the user copies by hand)
```

- Two kinds of processes write: the CLI (launched by AI tools) and the app. SQLite's WAL mode lets them read and write at the same time.
- After the CLI writes, it notifies the app with a Darwin notification (`notify_post`), and the app refreshes the history window.
- Every history item has the same shape (`ClipItem`) wherever it came from. Its origin is kept in `source`: `mcp` (saved by the AI), `hook` (saved automatically by the hook), `watch` (copied by hand), `imported` (from the prototype).

## Major design decisions

| Decision | Why |
|---|---|
| macOS only, written in Swift | Finding the text cursor, sending ⌘V, and system-wide hotkeys need macOS APIs |
| Implement MCP ourselves | The official Swift SDK needs Swift 6.1+, and the project should build with Swift 5.10. Only a small part of stdio JSON-RPC is used |
| The AI decides what to save; the hook only helps | What the user will carry out depends on context, so the AI's judgment comes first. The hook acts only when the AI forgot, and skips when unsure |
| Never edit the user's CLAUDE.md or other rule files | A distributed app should not rewrite its users' rules. The rules reach the AI through MCP `instructions`, the tool descriptions, and Claude Code's SessionStart hook |
| History stays on the Mac | It holds commands and drafts. Nothing needs to leave the machine; the only network access is the update check |
| Hand copies are never returned to the AI through MCP; the history isn't encrypted | That's the only security requirement for hand copies. The history is protected like other clipboard managers', not more ([Clipboard watcher](features/clipboard-watcher.md#design-decisions)) |
| Descriptions are one short sentence | They are scanned in a list. Longer text is cut to its first sentence when saved |
| Sign every build with the same self-signed certificate | When the signing requirement stays the same, updates keep the Accessibility permission. Apple's Developer ID can come once there are more users |
| No "Claude" in the name | Trademark |

## Requirements

- macOS 13 or later, Apple silicon and Intel (universal)
- Development: Swift 5.10 (Xcode 15.4) or later

## Feature documents

See the [documentation index](README.md#features).
