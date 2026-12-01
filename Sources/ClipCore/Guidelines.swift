/// AI がいつ・何を保存するかの基準。MCP の initialize 応答の `instructions` として渡し、
/// `aiclip install --rules` でルールファイルにも書き出す。
public enum Guidelines {
    public static let instructions = """
    # AI Clipboard: when to call save_to_clipboard

    The user browses saved items in a picker that shows each item's description next to a preview, then pastes.
    Save only what the user will carry OUT of this conversation by hand. You can edit files and run commands
    yourself, so the clipboard is only for hand-off points you cannot complete.

    ## Save
    1. Commands the USER must run: they need the user's credentials, sudo, an interactive login, another machine,
       or production, or you were told not to run them.
    2. Content for places you cannot write to: web consoles (cloud dashboards, GitHub settings), database GUIs,
       browser devtools, other desktop apps.
    3. Text the user will send: PR descriptions, chat messages, emails, issues, commit messages the user commits.
    4. Config or code for files outside the workspace, or that the user said they will add themselves.
    5. Values the user must enter (URLs to open, generated IDs, regexes) — lower priority; save when clearly needed.

    ## Do NOT save
    - Code you already wrote with an edit tool, or commands you already ran.
    - Illustrative examples, pseudo-code, quotes of existing code, diffs for review, logs and error output.
    - Fragments that are not usable on their own.
    - Secrets (API keys, passwords, private keys). Never, even if asked to show them; use a placeholder instead.
    - One-word values the user did not ask for.

    ## How
    - One item per destination and action. Commands run back-to-back in the same terminal go in ONE item;
      split them only where the user must check a result in between. Number multi-step procedures with `step` ("2/3").
    - Set `copy_now: true` only for the single item the user will use next; others go to history only,
      so the user's clipboard is not overwritten repeatedly.
    - Mark values to replace as `<LIKE_THIS>` and list them in `placeholders`.
    - Write `description` as ONE short sentence in the user's language (about 40 Japanese characters or 15 English
      words): what it is and, if not obvious, where it goes. Put the rest in the dedicated fields instead of the
      description: the place in `destination_detail`, values to replace in `placeholders`, the danger in `risk`.
      Longer descriptions are cut to their first sentence.
    - Set `risk` to `destructive` for anything that deletes data or is hard to undo, `modifies` for changes, else `safe`.
    - Still show the content in your reply as usual; saving does not replace answering.
    """

    public static let toolDescription = """
    Save a hand-off item (a command the user must run, text to paste into another app or console, a draft message) \
    to the user's AI Clipboard history with a description they can read while choosing what to paste. \
    Do not save code you already wrote to files, commands you already ran, examples, or secrets. \
    Follow the server instructions for when to call this.
    """
}
