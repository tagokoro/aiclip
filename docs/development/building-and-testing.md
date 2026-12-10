English | [日本語](building-and-testing.ja.md)

# Building and testing

## Requirements

- macOS 13 or later
- Swift 5.10 (Xcode 15.4) or later. The official MCP Swift SDK (which needs Swift 6.1+) is not used; MCP is implemented in this repository. When using newer language features, check that Swift 5.10 still builds.
- The only package dependency is Sparkle.

## Building

```bash
swift build                    # ClipCore, clipstash, ClipStashApp
./scripts/bundle.sh            # build build/ClipStash.app (universal, with Sparkle and clipstash inside)
./scripts/bundle.sh --install  # put it in ~/Applications (quits a running copy first)
```

`bundle.sh` signs with the certificate in `~/.clipstash-signing` if there is one, and ad hoc otherwise. With ad hoc signing the signing requirement changes on every build, so the Accessibility permission has to be granted again. See [Releasing](releasing.md).

## Tests

```bash
swift test
```

| Test | What it checks |
|---|---|
| `StoreTests` | History storage, duplicates, search, limits, concurrent writes |
| `MCPServerTests` | MCP messages and tools |
| `HookScenarioTests` | Stop hook rules. Precision ≥ 0.9 and recall ≥ 0.8 across `Scenarios/hook.json` |
| `IntegrationsTests` | Registering with and removing from AI tools |
| `PreviousNameTests` | Migration from previous names |
| `TextTests` | Cutting to one sentence, guessing the language |

CI (`.github/workflows/ci.yml`) runs `swift test` and `scripts/bundle.sh` on every PR and every push to main.

### Rules for tests

- When a test uses the history, use a temporary folder through `CLIPSTASH_HOME` or `Store(directory:)`. Use `Store(directory:readSettings: false)` so the real app settings (item limit and so on) aren't read.
- Test anything that rewrites AI tool configs with a temporary folder as HOME (`Integrations(home:)`).
- If a test uses the system clipboard, restore what was there.
- Add `LANG=en_US.UTF-8` when using `pbcopy` / `pbpaste` with Japanese text, or it gets garbled.
- When changing the hook rules, add scenarios to `Scenarios/hook.json` first.

## Running the app during development

Use a temporary folder so your real history and AI tool configs stay untouched.

```bash
CLIPSTASH_HOME="$(mktemp -d)" build/ClipStash.app/Contents/MacOS/ClipStashApp --show-picker
```

- On launch the app re-registers AI tools that were registered under a previous name. Keep that in mind on your own machine.
- `clipstash install` / `uninstall` rewrite the real AI tool config files.
- See [App windows](../features/app-windows.md#launch-arguments-for-development) for launch arguments.

## Manual checks

The UI has no automated tests. After changing it, check:

- The hotkey opens the popup; ↑↓, search, Enter, ⌘Enter, and esc work
- Enter pastes into TextEdit, a browser, an editor, and so on (with Accessibility allowed)
- The popup appears near the text cursor
- Changing the hotkey in settings takes effect without a restart
- Copies from a password manager are not recorded

## Screenshots

Images for the READMEs and docs (`docs/images/`) are taken by launching the app with a temporary `CLIPSTASH_HOME` filled with sample history, and capturing one window.

```bash
screencapture -o -l <window number> docs/images/picker-en.png
```

The popup closes when it loses focus, so capture it as soon as it appears. For English, launch with `-AppleLanguages '(en)'`.

## Icon and logo

The source artwork is the SVG files in `Resources/brand/`.

| File | Used for |
|---|---|
| `icon.svg` | The app icon |
| `logo.svg` | The README heading (icon + name) |
| `menubar.svg` | The menu bar icon (a template image: the cards from `icon.svg` in one color, with the clip and lines cut out) |
| `wordmark.svg` | The name alone (not used yet) |
| `icon-mono.svg` | A dark single-color version of the icon (not used yet) |

After changing an SVG, run `scripts/make-icon.sh` and commit the generated `Resources/AppIcon.icns`, `Resources/MenuBarIcon.png` (and `@2x`), and `docs/images/logo.png` too. It needs `rsvg-convert` and `magick` (`brew install librsvg imagemagick`). CI doesn't generate them; `bundle.sh` puts the committed files into the app.

- The icon is exported with the rounded plate at 824 of 1024 pixels, following the macOS icon grid.
- The menu bar icon is a PNG: as a PDF, macOS can't draw the masks rsvg writes, and nothing shows.
- The README logo is a PNG because SVG text is drawn with the viewer's fonts and looks different outside macOS.
