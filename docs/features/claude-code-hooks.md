English | [日本語](claude-code-hooks.ja.md)

# Claude Code hooks

## Purpose

Two hooks, available only in Claude Code, back up MCP.

| Hook | Command | Role |
|---|---|---|
| SessionStart | `clipstash hook session-start` | Gives the AI a short summary of the saving rules at the start of each session |
| Stop | `clipstash hook claude-code` | When the AI forgot to call `save_to_clipboard`, picks what the user will carry out from the reply and saves it |

Both are added and removed together with MCP by [Integrations](integrations.md).

## SessionStart

It only prints `Guidelines.sessionReminder` to stdout. Claude Code adds that to the session's context.

Appending the rules to the user's CLAUDE.md is deliberately avoided: a distributed app should not rewrite its users' rule files.

## Stop

### Behavior

1. Reads the hook JSON from stdin and opens the transcript at `transcript_path`. Does nothing when `stop_hook_active` is true.
2. Reads everything after the last user prompt as one turn: the reply text, the content written with Write / Edit and similar tools, and the commands run with Bash.
3. If the AI saved anything through MCP during that turn, does nothing (the AI's judgment wins).
4. Picks candidates from the reply and adds them to the history with `source: hook`. The clipboard is not touched.

### What it picks

When unsure, it doesn't save (precision first).

- **Code blocks**
  - Saved when the paragraph before has a hand-off cue ("paste", "run this", "実行してください", ...).
  - Shell blocks are saved even without a hand-off cue, except when an illustrative cue ("for example", "currently", "例えば", ...) is present without one.
- **Inline code**: only usable spans inside a sentence that has a hand-off cue and no self-action cue ("I'll", "let me", "こちらで", ...). Usable means a command (two or more words, the first looking like a command name), `KEY=VALUE`, or a URL. A leading `! ` or `$ ` is removed.

### What it skips

- Anything shorter than 3 characters
- Anything that looks like a secret
- Diffs, logs, and output (languages such as `diff` or `log`, or diff-shaped bodies)
- Content written to a file or commands run during the turn

### Description and destination

- The description is the sentence in the preceding paragraph that has a hand-off cue, or else the sentence right before the code. For inline code, it is the sentence containing it.
- The destination is guessed from the language and the preceding text: `terminal` for shell, `chat` when Slack or email is mentioned, `browser` for consoles and browsers, `file` when a file name appears, and `browser` for inline URLs.

## Design decisions

- **Do nothing in turns where the AI saved**: the AI's choice takes context into account, and this avoids saving twice.
- **Never save the whole reply**: it would fill the history with noise.
- **Look at inline code too**: real replies often hand things off inside a sentence ("this needs your password, so run `sudo chown -R $(whoami) /opt/homebrew`") rather than in a code block.

## Code

- `Sources/ClipCore/HookExtractor.swift`: reading the transcript and deciding
- `Sources/ClipCore/Guidelines.swift`: `sessionReminder`
- `Sources/clipstash/main.swift`: the `clipstash hook` entry point

## Tests

- `Tests/ClipCoreTests/Scenarios/hook.json`: scenarios of what should and shouldn't be saved
- `Tests/ClipCoreTests/HookScenarioTests.swift`: checks precision ≥ 0.9 and recall ≥ 0.8 across all scenarios, plus skip reasons and destination guesses

When you change the rules, add scenarios first, then change the code.
