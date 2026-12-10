English | [日本語](documentation.ja.md)

# Documentation rules

ClipStash is open source. Only documents that help a developer who is new to the project go into the repository.

## Where things go

| Location | Contents | Audience |
|---|---|---|
| `README.md` / `README.ja.md` | What the app does, installing, privacy, using the CLI | Users |
| `docs/architecture.md` | The big picture: components, data flow, major design decisions | Developers |
| `docs/features/*.md` | One design document per feature: what it does, how it works, why, where the code and tests are | Developers |
| `docs/development/*.md` | Development rules: building and testing, evaluation, localization, releasing, this document | Developers and maintainers |
| `docs/images/` | Images used by the READMEs and docs | — |
| `CLAUDE.md` | Entry point for AI agents: pointers into docs and a few short rules | AI agents |
| `local/` (not in git) | Handoff notes, work logs, personal plans and TODOs | You only |
| `CLAUDE.local.md` (not in git) | Instructions to AI about your own machine and workflow | Your AI agent |

## What stays out of the repository

Write these in `local/` or `CLAUDE.local.md`. Both are in `.gitignore`.

- Progress, work logs, "what to do next"
- The state of your own Mac (installed apps, registered tools, local folder names)
- Dated history ("made search faster on Mar 14"). Design documents record only the outcome
- Unapproved plans and personal notes

When unsure, ask: "Would this help another developer change the code?" If not, leave it out.

## How to write

### Language

- Every document in docs exists in English and Japanese: `name.md` for English, `name.ja.md` for Japanese.
- The first line links to the other language (`English | [日本語](name.ja.md)`).
- When you change one, change the other in the same change (the same PR). If they disagree, English is authoritative and the Japanese is brought in line.
- Code comments and the source strings of the UI stay in Japanese (see [Localization](localization.md)).

### What a feature document covers

Use these headings as the default. Drop the ones that don't apply.

1. **Purpose**: why the feature exists (1–3 sentences)
2. **Behavior**: what users or the AI see
3. **How it works**: data flow, storage, key decisions the code makes
4. **Design decisions**: alternatives not taken, and why
5. **Code**: the main files and types
6. **Tests**: where and what is verified

### What not to write

- Details the code already makes plain (argument lists, line-by-line logic)
- Dates and "it used to be…". If the history explains a choice, state it in the present: "X, because Y"
- Steps that depend on one person's environment

### Style

- Short sentences, one idea per sentence.
- Explain a technical term the first time it appears, or use a plainer word.

## When you change documents

- When you change how the code behaves, update the matching document in the same PR.
- When you add a feature, add a document under `docs/features/`, and list it in `docs/README.md` and `docs/architecture.md`.
- When you move or rename a file, find links with `grep -rn "docs/" .` and fix them. Source comments point into docs too.

## Things with two sources of truth

| Human-readable source | Form used by AI or programs | How to keep them in sync |
|---|---|---|
| [Saving rules](../features/saving-rules.md) | `Sources/ClipCore/Guidelines.swift` | Change both together, then measure with `swift test` and `eval/run.sh` |
| On-screen strings (Japanese in the source) | `Resources/Localizable.xcstrings` | Collect with `scripts/sync-strings.sh` and fill in the English |
