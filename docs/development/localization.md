English | [日本語](localization.ja.md)

# Localization

## Approach

- On-screen strings are written in Japanese in the source (Japanese is the source language). English translations live in `Resources/Localizable.xcstrings`.
- Systems set to a language other than Japanese or English get English (`CFBundleDevelopmentRegion` is `en`).
- CLI output is Japanese only for now.

## Writing strings

| Where | How |
|---|---|
| SwiftUI `Text("…")`, `Button("…")`, and so on | Written as is; they get translated |
| AppKit strings, and strings from `ClipCore` shown on screen | `String(localized: "…")` |
| Strings built from parts | Don't split a sentence into parts; write the whole sentence, e.g. `String(localized: "\(app) でコピーしたコマンド（\(n)行）")`. Word order differs between languages |
| Strings not shown on screen (logs, identifiers) | Not translated |

## After adding or changing strings

```bash
scripts/sync-strings.sh
```

This collects strings from the source into `Resources/Localizable.xcstrings`. Then fill in the English for the new entries.

## How strings get into the app

`scripts/bundle.sh` produces them when building the app.

- English: `xcstringstool` compiles `en.lproj` from the `.xcstrings` file.
- Japanese: a `ja.lproj` table is generated with every string mapped to its own key (the Japanese source). If the Japanese table were missing a string, a Japanese system would fall back to the development language's (English) table.

## Checking

Launch the app with `-AppleLanguages '(en)'` or `'(ja)'` and look at the screens.
