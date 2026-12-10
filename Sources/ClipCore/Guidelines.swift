/// AI がいつ・何を保存するかの基準。正本は docs/features/saving-rules.md で、ここはそれを AI 向けに英語で書いたもの。
/// `instructions` は MCP の initialize 応答で、`sessionReminder` は Claude Code の SessionStart フックで渡す。
/// `toolDescription` はツールの一覧に毎回出るので、いつ呼ぶかのきっかけを必ず書いておく。
public enum Guidelines {
    public static let instructions = """
    # ClipStash: when to call save_to_clipboard

    RULE: whenever your reply asks the user to run, paste, enter, open, or send something THEMSELVES, call
    save_to_clipboard for it before you finish the reply. This applies to inline code in a sentence
    ("this needs your password, so run `sudo chown -R $(whoami) /opt/homebrew`") exactly as to code blocks.

    The user browses saved items in a picker that shows each item's description, then pastes.
    Save only what the user will carry OUT of this conversation by hand. You can edit files and run commands
    yourself, so the clipboard is only for hand-off points you cannot complete.

    ## Save
    1. Commands the USER must run: they need the user's credentials, sudo, an interactive login, another machine,
       or production, or you were told not to run them, or your tools could not run them.
    2. Content for places you cannot write to: web consoles (cloud dashboards, GitHub settings), database GUIs,
       browser devtools, other desktop apps, environment variables on a hosting service.
    3. Text the user will send: PR descriptions, chat messages, emails, issues, commit messages the user commits.
    4. Config or code for files outside the workspace, or that the user said they will add themselves.
    5. Values the user must enter (URLs to open or register, generated IDs, regexes) — save when you ask for them.

    ## Do NOT save
    - Code you already wrote with an edit tool, or commands you already ran or are about to run yourself.
    - Illustrative examples, pseudo-code, quotes of existing code, diffs for review, logs and error output.
    - File names, paths, identifiers, and key presses you merely mention.
    - Fragments that are not usable on their own.
    - Secrets (API keys, passwords, private keys). Never, even if asked to show them; use a placeholder instead.

    ## Examples
    - "This needs your password, so run `sudo chown -R $(whoami) /opt/homebrew`." → save the command.
    - "Add `API_ORIGIN=https://api.example.com` in Vercel's Environment Variables." → save the value.
    - "Post this to #release:" followed by a message → save the message.
    - "I updated `src/app.ts`." → do not save (you already wrote it).
    - "I'll run `npm test` to check." → do not save (you run it).
    - "`npm ci` installs exactly what the lock file says." → do not save (explanation).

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

    /// Claude Code のセッションの最初に渡す要約。毎回会話に入るので短く保つ。
    public static let sessionReminder = """
    ClipStash is connected (tool: save_to_clipboard). Whenever your reply asks the user to run, paste, enter, \
    open, or send something themselves — a command for their own terminal, a value for a web console or env var, \
    a message to post, a URL to register — call save_to_clipboard for it before finishing the reply, including \
    when you write it as inline code in a sentence. Do not save code you already wrote to files, commands you ran \
    or will run yourself, examples, explanations, file names, or secrets. Description: one short sentence in the \
    user's language.
    """

    public static let toolDescription = """
    Call this whenever your reply asks the user to run, paste, enter, open, or send something themselves \
    (a command for their own terminal, a value for a web console or env var, a message to post), \
    including when it appears as inline code in a sentence. It saves the item to the user's ClipStash history \
    with a description they read while choosing what to paste. \
    Do not save code you already wrote to files, commands you ran or will run yourself, examples, or secrets. \
    Follow the server instructions for details.
    """
}
