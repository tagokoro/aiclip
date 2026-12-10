English | [日本語](saving-rules.ja.md)

# Saving rules

The rules for when the AI saves with `save_to_clipboard`, and for when Claude Code's Stop hook saves automatically. This document is the source of truth; the text given to the AI is `Sources/ClipCore/Guidelines.swift`. When you change the rules, change both, and measure with `swift test` and [`eval/run.sh`](../development/evaluation.md).

## Principle

**Save only what the user will carry out of this conversation by hand.**

The AI can edit files and run commands itself, so the clipboard is only needed where the user hands something to a place the AI cannot reach.

## Trigger

Save whenever the reply asks the user to run, paste, enter, open, or send something **themselves**. Inline code in a sentence ("this needs your password, so run `sudo chown -R $(whoami) /opt/homebrew`") counts exactly as a code block does.

Don't save what the AI says it will run or check itself ("I'll run `npm test` to check").

## Save

1. **Commands the user must run**: they need the user's credentials, sudo, or an interactive login; they run on another machine or in production; the AI must not or could not run them.
2. **Content for places the AI cannot write to**: web consoles, database GUIs, browser devtools, other apps, environment variables on a hosting service.
3. **Text the user will send**: PR descriptions, chat messages, emails, issues, commit messages the user commits.
4. **Config or code for files outside the workspace**, or that the user said they will add themselves.
5. **Values the user must enter**: URLs to open or register, generated IDs, regexes.

## Don't save

- Code the AI already wrote to a file, commands it already ran or is about to run itself
- Illustrative examples, pseudo-code, quotes of existing code, diffs for review, logs and error output
- File names, paths, identifiers, and key presses merely mentioned
- Fragments that are not usable on their own
- Secrets (API keys, passwords, private keys). Never, even when asked; use a placeholder instead

## How to save

- One item per destination and action. Commands run back-to-back in the same terminal go in one item; split where the user must check a result in between. Numbered procedures get a `step` ("2/3").
- Put on the system clipboard (`copy_now`) only the one item the user will use next, so the user's clipboard isn't overwritten again and again.
- Mark values to replace as `<LIKE_THIS>` and list them in `placeholders`.
- The description is one short sentence in the user's language (about 15 English words or 40 Japanese characters). Longer text is cut to its first sentence and 80 characters when saved (`Text.oneSentence`).
- Put the specific place in `destination_detail`, values to replace in `placeholders`, and the impact in `risk`, not in the description.
- Set `risk` to `destructive` for anything that deletes data or is hard to undo, `modifies` for changes, and `safe` otherwise.

## How the rules reach the AI

The user's CLAUDE.md and other rule files are never edited.

| Channel | AI tools reached | Contents |
|---|---|---|
| `instructions` in the MCP `initialize` response | Every MCP client | The full rules (`Guidelines.instructions`) |
| Tool description | All | The trigger and a summary (`Guidelines.toolDescription`). Shown with the tool list every time |
| SessionStart hook | Claude Code | A short summary at the start of each session (`Guidelines.sessionReminder`) |

The Stop hook applies the same rules mechanically. See [Claude Code hooks](claude-code-hooks.md).
