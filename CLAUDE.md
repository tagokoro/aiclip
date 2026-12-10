# ClipStash

A macOS app that keeps what the user will carry out of an AI's reply by hand (commands to run, values to paste, text to send) in a history with a one-sentence description each, and pastes it from a ⌥V popup. Free and open source.

## Read first

- `docs/README.md`: index of the developer docs
- `docs/architecture.md`: components, data flow, major design decisions
- `docs/features/`: one design document per feature
- `docs/development/`: building and testing, evaluation, localization, releasing, documentation rules

If `CLAUDE.local.md` exists, follow it too (personal notes, not in git).

## Rules

- Name: `ClipStash` for the display name and the app (`ClipStash.app`); `clipstash` for the CLI and MCP server name; bundle ID `com.clipstash.app`; env vars `CLIPSTASH_*`. Never put "Claude" in the name (trademark). Previous names live only in `Sources/ClipCore/PreviousName.swift` (`docs/features/migration.md`).
- The AI saves only what the user carries out of the conversation by hand. The source of truth is `docs/features/saving-rules.md`; the text given to the AI is `Sources/ClipCore/Guidelines.swift`. Change both together, run `swift test`, and measure with `eval/run.sh`.
- Never edit the user's CLAUDE.md or other rule files from the app.
- Descriptions are one short sentence (`Text.oneSentence`).
- Swift 5.10 must keep building. The official MCP Swift SDK (Swift 6.1+) is not used.
- Test with `swift test`. Hook rules are measured by `Tests/ClipCoreTests/Scenarios/hook.json` (precision ≥ 0.9, recall ≥ 0.8).
- In tests, point `CLIPSTASH_HOME` at a temporary folder and use `Store(directory:readSettings: false)`. Restore the clipboard if a test uses it. Add `LANG=en_US.UTF-8` when piping Japanese through `pbcopy`.

## Ask the user before

- Anything that rewrites AI tool configs (`clipstash install` / `uninstall`, launching the app against the real HOME).
- Running `eval/run.sh` (it costs API usage).
- Committing, pushing, tagging, or publishing.

## Documentation

Follow `docs/development/documentation.md`:

- Update the matching document in the same change as the code.
- Every document in `docs/` has an English `name.md` and a Japanese `name.ja.md`; change both.
- Progress notes, work logs, and anything about one person's machine go in `local/` or `CLAUDE.local.md` (both gitignored), never in `docs/`.
