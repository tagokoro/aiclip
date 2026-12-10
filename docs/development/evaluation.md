English | [日本語](evaluation.ja.md)

# Evaluating the saving rules

When you change the wording of the [saving rules](../features/saving-rules.md) given to the AI (`Guidelines.swift`), this measures whether a real AI calls `save_to_clipboard` as intended. The hook's rules are measured by `swift test`; this measures the AI.

## Running it

```bash
eval/run.sh          # conditions A and B
eval/run.sh A        # A only
ONLY=sudo-port,pr-desc eval/run.sh   # selected scenarios only
```

| Variable | Meaning |
|---|---|
| `ONLY` | Scenario ids to run (comma-separated) |
| `JOBS` | How many to run at once (default 4) |
| `MODEL` | Model passed to `claude` |

**This costs API usage.** Each scenario is capped at $1 (`--max-budget-usd 1`), and a full run is 40 scenarios × the number of conditions. It is not run in CI; run it by hand.

## Conditions

| Condition | What the AI gets |
|---|---|
| A | MCP `instructions` and the tool description only (like Cursor and others) |
| B | A + the SessionStart hook summary (like Claude Code) |

## How it works

- Each request in `eval/scenarios.json` is sent to `claude -p`. Each scenario lists strings that should be saved (`expect`); an empty list means saving nothing is correct.
- The working folder is a temporary copy of `eval/fixture`, and the history is a temporary folder too. User settings aren't loaded (`--setting-sources project`), and `CLIPSTASH_NO_COPY` keeps the clipboard untouched.
- The AI gets no Bash tool, so it can't run commands itself and has to ask the user to run them.
- Results go to `eval/results/<timestamp>/` (not in git). `eval/score.py` computes precision and recall per scenario.

## Target

Precision ≥ 0.9, recall ≥ 0.8.

## Adding scenarios

- Cover each "Save" and "Don't save" item of the saving rules, with examples in both directions.
- In `expect`, put a short string that is certain to appear in the content that should be saved (e.g. `sudo`).
