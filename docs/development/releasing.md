English | [日本語](releasing.ja.md)

# Releasing

For maintainers.

## Distribution approach

- A DMG on GitHub Releases. Opening it shows the app next to a link to Applications, so users drag to install.
- The app is not signed or notarized with an Apple Developer ID yet. Instead, **every build is signed with the same self-signed certificate**. The signing requirement (bundle ID + certificate) stays the same, so updates keep the Accessibility permission.
- Because the app isn't notarized, users have to get past the "unidentified developer" warning once. The steps are in the README.
- Automatic updates use Sparkle 2. Update files are signed with Sparkle's own EdDSA key, so they can't be tampered with even without Apple's signature.
- A Homebrew cask will come after switching to a Developer ID (Homebrew is strict about non-notarized casks).

## Keys (once)

```bash
scripts/make-signing-keys.sh
```

Creates the following in `~/.clipstash-signing` (override with `CLIPSTASH_SIGNING_DIR`). Existing files are not recreated.

| File | Purpose |
|---|---|
| `identity.p12` / `password` | Self-signed certificate that signs the app |
| `sparkle-ed25519` | Private key that signs update files. The public key is written to `Resources/sparkle-public-key` |

**Back both up somewhere else.** Losing the certificate means every user has to grant the permission again; losing the Sparkle key means automatic updates stop reaching users.

## GitHub Secrets

Used by `.github/workflows/release.yml`.

| Name | Contents |
|---|---|
| `SIGN_P12_BASE64` | `identity.p12` in base64 |
| `SIGN_P12_PASSWORD` | Contents of `password` |
| `SPARKLE_ED_KEY` | Contents of `sparkle-ed25519` |

## Making a release

1. Push a tag like `v0.2.0`.
2. CI runs the tests, builds a signed `ClipStash-<version>.dmg` and `appcast.xml`, and attaches them to a GitHub Release.

To build the same files locally:

```bash
VERSION=0.2.0 scripts/release.sh            # into build/release/
VERSION=0.2.0 scripts/release.sh --publish  # and create the GitHub Release
```

## How automatic updates work

- The app checks `https://github.com/tagokoro/clipstash/releases/latest/download/appcast.xml` (`bundle.sh` writes it to `SUFeedURL` in `Info.plist`).
- The appcast lists only the current version and is attached to the latest release.
- If the repository isn't public, users' apps can't fetch the appcast.

## Scripts

| Script | What it does |
|---|---|
| `scripts/bundle.sh` | Builds and signs `build/ClipStash.app` (universal, with Sparkle, the clipstash CLI, the icon, and the localization tables) |
| `scripts/make-dmg.sh` | Builds `build/ClipStash-<version>.dmg` (`hdiutil`) |
| `scripts/release.sh` | Builds the DMG and appcast; `--publish` attaches them to a GitHub Release |
| `scripts/make-signing-keys.sh` | Creates the certificate and the Sparkle key |
| `scripts/make-icon.sh` | Exports the app icon and the README logo from the SVGs ([Building and testing](building-and-testing.md#icon-and-logo)) |

`bundle.sh` loads the certificate into a temporary keychain to sign, then restores the keychain search list. It also re-signs Sparkle's XPC services and Updater.app with the same certificate.

## Switching to a Developer ID

1. Join the Apple Developer Program.
2. Pass the Developer ID certificate's name in `SIGN_IDENTITY` (`bundle.sh` already supports it).
3. Add the hardened runtime and notarization (`notarytool`, `stapler`).
4. The signing requirement changes, so users have to grant the permission once more. Say so in the release notes.
