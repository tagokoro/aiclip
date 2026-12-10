<h1 align="center"><img src="docs/images/logo.png" width="360" alt="ClipStash"></h1>

English | [日本語](README.ja.md)

A macOS app that keeps the things you need to take out of an AI conversation — commands to run yourself, settings to paste into another app, messages to send — in a history with **a one-sentence description** each. Press ⌥V where you want to paste, pick one, and it's pasted.

- AI tools (Claude Code, Claude Desktop, Cursor, VS Code) save items over MCP with a description, a destination, and a risk level
- If you turn it on, things you copy yourself with ⌘C are recorded too, with the name of the app (copies password managers mark as private and common forms of API keys are excluded). It's off by default and not recommended; see [Privacy](#privacy)
- ⌥V shows the list next to the text cursor; only the selected row expands to show its content. Enter pastes it into the app you were using

<img src="docs/images/picker-en.png" width="560" alt="The ⌥V popup: one-sentence descriptions, with the selected row showing its content">

## Install

Requires macOS 13 or later (Apple silicon and Intel).

1. Download `ClipStash-<version>.dmg` from [Releases](https://github.com/tagokoro/clipstash/releases/latest).
2. Open the DMG and drag ClipStash to the Applications folder.
3. The first time you open it, macOS says it can't verify the developer, because the app isn't notarized by Apple. Open it in one of these ways:
   - **macOS 15 or later**: try to open it once, then click "Open Anyway" near the bottom of System Settings → Privacy & Security.
   - **macOS 13 or 14**: Control-click the app in Finder and choose "Open".
   - **From Terminal**: `xattr -dr com.apple.quarantine "/Applications/ClipStash.app"`

On first launch, a setup window walks you through allowing Accessibility, choosing a shortcut, and connecting your AI tools. You can change these later from the menu bar icon → "Settings…".

<img src="docs/images/onboarding-en.png" width="480" alt="The first step of the setup window: allowing Accessibility">

### Updates

The app checks for new versions automatically ([Sparkle](https://sparkle-project.org)); you can also choose "Check for Updates…" from the menu bar icon. Updates are signed with an EdDSA key, and the app is always signed with the same certificate, so the Accessibility permission stays in place after updating.

## Privacy

- Your history is stored only on your Mac, in `~/Library/Application Support/ClipStash/history.sqlite`.
- No usage data is sent anywhere. The only network access is fetching appcast.xml from GitHub to check for updates.
- Copies that password managers mark as private, and common forms of API keys, private keys, and `password=...` lines, are not recorded. Not every secret can be recognized, though: a bare password or a key in an unfamiliar format can still be recorded.
- The history is not encrypted. AI tools that can read files on your Mac (Claude Code and the like) can read it. That's why recording what you copy yourself is off by default and not recommended (Settings → Privacy; turning it off again deletes what was recorded). If you turn it on, those items are deleted after 1 day by default (Settings → History), and they are never returned to AI tools through MCP or the `clipstash` command.

## The clipstash command

It's bundled with the app (`ClipStash.app/Contents/MacOS/clipstash`). Its output is in Japanese for now.

| Command | What it does |
|---|---|
| `clipstash install <claude-code\|claude-desktop\|cursor\|vscode\|all>` | Connect an AI tool. Config files are backed up before they're changed |
| `clipstash uninstall <…>` | Disconnect |
| `clipstash status` | Show which tools are connected |
| `clipstash list [query]` / `show N` / `copy N` | Browse and copy what AI saved (things you copied yourself are left out) |
| `clipstash guidelines` | The rules given to AI for when to save |
| `clipstash mcp` / `clipstash hook claude-code` | Called by AI tools (not for direct use) |

## When AI saves something

Only things you'll carry out of the conversation by hand. Code the AI already wrote to a file, commands it already ran, examples, logs, and secrets are not saved. See `clipstash guidelines` or [Saving rules](docs/features/saving-rules.md) for the full rules.

## Development

```bash
swift test                     # tests
./scripts/bundle.sh            # build build/ClipStash.app
./scripts/bundle.sh --install  # put it in ~/Applications
```

Design documents, development rules, and the release process are in [docs/](docs/README.md).

## License

MIT
