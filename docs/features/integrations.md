English | [日本語](integrations.ja.md)

# Integrations

## Purpose

Lets AI tools use ClipStash's MCP server (and Claude Code hooks) without users editing config files by hand. Onboarding, the Integrations tab in settings, and `clipstash install` / `uninstall` all call the same code.

## Where it registers

| Client | Location | What |
|---|---|---|
| Claude Code | `claude mcp add --scope user` and `hooks` in `~/.claude/settings.json` | MCP, SessionStart and Stop hooks |
| Claude Desktop | `mcpServers` in `~/Library/Application Support/Claude/claude_desktop_config.json` | MCP |
| Cursor | `mcpServers` in `~/.cursor/mcp.json` | MCP |
| VS Code | `servers` in `~/Library/Application Support/Code/User/mcp.json` (`type: stdio`) | MCP |

The MCP command is the absolute path of the `clipstash` bundled in the app, with the argument `mcp`.

## How it works

- Existing config files are read as JSON, and only ClipStash's entries are added or removed. Other servers and hooks are left alone.
- Before writing, a backup is saved next to the file as `<file>.bak-ClipStash-<time>`.
- Files that can't be read as JSON (for example, with comments) are not rewritten; the user is asked to add the entry by hand.
- For Claude Code, MCP is registered with the `claude` command. GUI apps don't get Homebrew's PATH, so `claude` is looked up in common locations and through a login shell.
- Only hooks whose command contains `clipstash` or a previous CLI name (`PreviousName.commandNames`) together with ` hook ` are replaced.
- Status comes from `~/.claude.json` for Claude Code and from each config file for the others.
- Onboarding pre-checks tools whose config folder exists.

## Design decisions

- **Back up before writing**: breaking a user's config file can break the AI tool itself.
- **Uninstall restores the original**: so removing the app doesn't leave broken registrations behind.
- **Never write to the user's rule files (CLAUDE.md and others)**: see [Saving rules](saving-rules.md#how-the-rules-reach-the-ai).
- Because this rewrites AI tool configs, don't try it against your real HOME during development; tests use a temporary folder as HOME.

## Code

- `Sources/ClipCore/Integrations.swift`: install, uninstall, status
- `Sources/clipstash/main.swift`: `install` / `uninstall` / `status`
- `Sources/ClipStashApp/SettingsView.swift` (Integrations), `Sources/ClipStashApp/OnboardingView.swift`

## Tests

- `Tests/ClipCoreTests/IntegrationsTests.swift`: keeping other entries and backing up, creating missing files, VS Code's format, refusing JSON with comments, Claude Code MCP and hooks (keeping other hooks), no `claude` command, replacing registrations under previous names, reading status
