English | [日本語](history-store.ja.md)

# History store

## Purpose

Keeps items from MCP, the hook, and the clipboard watcher in one place, readable from the popup, the history window, and the CLI.

## Location

- `~/Library/Application Support/ClipStash/history.sqlite`
- When the `CLIPSTASH_HOME` environment variable is set, that folder is used instead (so tests and evaluation never touch a user's real history).

## Item shape (`ClipItem`)

| Field | Contents |
|---|---|
| `id` | Creation time (milliseconds) + first 6 characters of the hash |
| `title` / `description` | Label and one-sentence description shown in the list |
| `content` | What gets pasted |
| `language` / `kind` | Code language and kind (`command` / `code` / `text`) |
| `source` | Origin: `mcp` / `hook` / `watch` / `imported` |
| `prompt` | The user's request at the time (set by the hook; searchable) |
| `destination` / `destination_detail` / `risk` / `placeholders` / `step` | Same as the [MCP server](mcp-server.md) input |
| `pinned` | Pinned |
| `hash` | Hash of the content without surrounding whitespace (64-bit FNV-1a). Used to find duplicates |

## How it works

### Reading and writing from several processes

The app and the CLI launched by AI tools (MCP, hooks) write at the same time. SQLite is opened in WAL mode with a 5-second busy timeout. After a write, `notify_post("com.clipstash.changed")` is sent, and the app refreshes its windows when it receives it.

### Duplicates

If the same content (same hash) already exists, it is moved to the top instead of added again. Descriptions are overwritten as follows:

- A description the AI gave through MCP is never replaced by an automatic one from the hook or watcher
- An automatic description is replaced by the AI's
- When the AI saves content that already exists as a hand copy (or a prototype import), the item takes the AI's source (`mcp` or `hook`), even without a description. Otherwise it would stay out of `list_clipboard` and the CLI and be deleted on the hand-copy schedule. An `mcp` item never goes back to `hook` or `watch`

### Search

- Title, description, content, and prompt are searched with FTS5 full-text search. Japanese has no spaces between words, so the index uses trigrams (3-character pieces).
- Trigrams can't match fewer than 3 characters, so queries of 1–2 characters use `LIKE`.
- Results are pinned first, then newest first. They can be filtered by `source` (used to keep hand copies out of the MCP server and the CLI).

### Limits and retention

- On each add, items over the count limit (default 500) or older than the retention period (default: forever) are deleted. Pinned items are never deleted and don't count toward the limit.
- Hand copies (`source: watch`) have their own, shorter retention period (`watchRetentionHours`, default 24 hours; 0 means the same as the overall period). Hand copies are usually pasted right away, so they don't need to stay as long as what the AI saved.
- The app also deletes expired items at launch and every hour, so hand copies don't stay while nothing new is added.
- The limits live in the app's settings (UserDefaults domain `com.clipstash.app`), and the CLI reads the same values. The MCP server runs for hours, so they are read again before each deletion run, picking up changes made in the app. `Store(readSettings: false)` skips them (for tests).

### Pasted items move up

An item chosen in the popup gets its time set to now, so it moves to the top.

## Design decisions

- **SQLite**: the prototype's JSONL file could break when several processes rewrote it. SQLite ships with macOS and adds no dependency.
- **FNV-1a for the hash**: it's only for spotting duplicates, so a cryptographic hash isn't needed.

## Code

- `Sources/ClipCore/ClipItem.swift`: model and hash
- `Sources/ClipCore/Store.swift`: schema, add, search, delete, limits
- `Sources/ClipCore/Detect.swift`: guessing language, kind, and secrets; `Text` (cutting to one sentence and so on)

## Tests

- `Tests/ClipCoreTests/StoreTests.swift`: add and list, duplicates and description priority, moving a hand copy to the AI's source, limits and retention (keeping pinned items, the shorter period for hand copies), Japanese and short-query search, filtering by source, keeping the search index in sync, concurrent writes from two connections, importing the prototype history
- `Tests/ClipCoreTests/TextTests.swift`: splitting sentences, cutting to one sentence, guessing the language
