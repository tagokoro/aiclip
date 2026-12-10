English | [日本語](mcp-server.ja.md)

# MCP server

## Purpose

The entry point AI tools use to save into the history. An AI tool launches `clipstash mcp` as a child process and speaks MCP (Model Context Protocol) over stdin and stdout.

## Behavior

### `initialize`

- Supported protocol versions: `2025-06-18`, `2025-03-26`, `2024-11-05`. If the client asks for a supported version, that one is returned; otherwise the newest.
- `instructions` carries the full [saving rules](saving-rules.md) (`Guidelines.instructions`).

### Tools

| Tool | What it does |
|---|---|
| `save_to_clipboard` | Saves one item. With `copy_now: true` it also goes on the system clipboard |
| `list_clipboard` | Returns titles and descriptions of recent items saved from AI replies (read-only) |

`save_to_clipboard` input:

| Field | Required | Contents |
|---|---|---|
| `content` | ✓ | Exactly what to paste |
| `title` | ✓ | Short label for the list |
| `description` | ✓ | One sentence. Only the first sentence is kept |
| `destination` | ✓ | `terminal` / `file` / `browser` / `app` / `chat` / `other` |
| `destination_detail` | | The specific place (e.g. "GitHub > Settings > Secrets") |
| `risk` | | `safe` / `modifies` / `destructive` |
| `placeholders` | | Strings the user must replace |
| `step` | | Position in a procedure (e.g. "2/3") |
| `copy_now` | | Also put it on the clipboard now (default false) |
| `language` | | Code language |

## How it works

- Reads one JSON-RPC 2.0 message per line and answers with one line. Notifications (no `id`) get no answer.
- Content that looks like a secret (`Detect.looksSecret`: API key shapes, private keys, `password=...` and so on) is refused with an error that tells the AI to use a placeholder.
- When `destination` is `terminal` and `language` is empty, the item's kind becomes "command".
- Saving goes through `Store.add` in the [history store](history-store.md). If the same content already exists, it is moved to the top instead of added again.
- When the `CLIPSTASH_NO_COPY` environment variable is set, nothing is copied to the clipboard (so evaluation runs don't touch the user's clipboard).

## Design decisions

- **No official Swift SDK**: it needs Swift 6.1+. Only `initialize`, `ping`, `tools/list`, and `tools/call` are used, so our own implementation stays small.
- **The full rules go in `instructions`**: every MCP client reads them. The tool description also always states when to call the tool, because the tool list is sent to the AI every time and so reaches clients that ignore `instructions`.
- **`copy_now` defaults to false**: so the user's clipboard isn't overwritten every time the AI saves something.
- **`list_clipboard` returns only items from AI replies** (source `mcp` or `hook`): things the user copied by hand have the first line of their content as the title, which may hold a password or a private message, and anything returned here is sent to the AI provider. Items imported from the prototype are left out too, since they can include hand-copied ones.

## Code

- `Sources/ClipCore/MCPServer.swift`: protocol handling and tools
- `Sources/ClipCore/Guidelines.swift`: the text of `instructions` and the tool description
- `Sources/clipstash/main.swift`: the `clipstash mcp` entry point and copying to the clipboard

## Tests

- `Tests/ClipCoreTests/MCPServerTests.swift`: the `initialize` response, the tool list, saving, refusing secrets, cutting descriptions to one sentence, `list_clipboard` leaving out hand-copied items
