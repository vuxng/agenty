<img src="docs/images/icon.png" width="128" alt="Agenty icon">

# Agenty

A small macOS menu-bar app that shows how much of your Claude, Codex, Grok and OpenCode Go subscription limits you have used (the 5-hour session, weekly and monthly windows, and per-model windows) and when they reset. Grok supports usage and the Agents page, but has no Instructions or Config page; OpenCode Go supports usage only.

<img src="docs/images/popover.png" width="340" alt="The Agenty popover with sample data: Claude at 42% of its 5-hour session and 64% of its weekly limit, Codex at 83% of its weekly limit">

## Features

- Menu-bar glyph in three styles (bars, a single ring, or each provider's logo with its percentage) so you can see at a glance whether a limit is close.
- Popover with every window, its percentage and its reset time, plus your plan and any credit balance.
- Main window with Usage, Instructions, Config and Agents pages, opened with the Open Agenty button in the popover. Usage shows your Claude, Codex, Grok and OpenCode Go limits side by side.
- Instructions page to edit `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` in Markdown. Save with the Save button or Command-S; Agenty creates the file if it is missing. Changes apply to new sessions. If Codex is using `AGENTS.override.md`, the page warns that it ignores `AGENTS.md`.
- Usage turns orange and red at levels you choose, 80% and 95% by default.
- Notifications at those levels and when a limit resets.
- Launch at login and a configurable refresh interval.
- Optionally, the email of the signed-in account on each provider card (off by default).
- Updates itself, and asks before installing.
- English and Vietnamese UI.

The Config page edits your Claude and Codex user settings, including models, permissions, sandbox options and plugins. Use the controls or edit the file directly, then save with the Save button or Command-S. Agenty asks before saving risky settings from the controls and before quitting with unsaved changes. Changes apply to new sessions.

The Agents page lists your agents in `~/.claude/agents`, `~/.codex/agents` and `~/.grok/agents`, with their models and a detail page for each agent. It is read-only; Agenty never writes to these folders. The Codex tab requires the Codex CLI.

## Settings

Open Settings with the gear in the popover.

<img src="docs/images/settings.png" width="460" alt="The Notifications pane of the Agenty settings window">

- **General:** launch at login, refresh interval, what the menu bar shows, the account email, and updates.
- **Providers:** turn Claude, Codex, Grok and OpenCode Go on or off. Grok and OpenCode Go are off by default; turn one on here to track its usage. Set the path to `codex`, `grok` or `opencode` if Agenty does not find it on its own.
- **Notifications:** turn notifications on or off, and set the warning and critical levels. The levels also set the usage colors, so they still apply with notifications off.

## Supported providers

| Provider | Status |
|---|---|
| Claude (Claude Code) | Supported |
| Codex (Codex CLI) | Supported |
| Grok (Grok CLI) | Supported, usage and Agents |
| OpenCode Go (OpenCode CLI) | Supported, usage only |

## Requirements

- macOS 27 on Apple Silicon (arm64 only)
- Signed in to the CLIs you want to track: `claude`, `codex`, `grok` and `opencode`
- For OpenCode Go, an OpenCode account sign-in (`opencode auth login opencode --method device`; a plain API-key login does not expose usage) and OpenCode 2.2 or later

## Warning: unofficial APIs

Agenty relies on endpoints and methods that are not public, documented APIs: `/api/oauth/usage` and `/api/oauth/profile` (Claude), `codex app-server` (Codex), `_x.ai/billing` through `grok agent` (Grok), and the experimental `/api/experimental/usage/limits` route through `opencode api` (OpenCode Go). They can change or break at any time without notice.

If Claude answers with a rate limit, Agenty says so in the popover and waits before asking again, even if you press Refresh.

## Privacy

What Agenty does itself:

- Your Claude token never leaves your machine, except in the requests Agenty sends to `api.anthropic.com` to read your Claude usage and profile. The profile gives your account email and organization name. It's fetched when Agenty starts or Claude Code renews its token, even when the Settings toggle hides the email.
- Agenty reads Claude Code's login, the only credential it touches, to make those requests, and never writes or logs it. Agenty never refreshes the token. Claude Code refreshes its own login; if it has expired, open Claude Code once.
- Agenty never sends prompts to any model.
- The update check reads `appcast.xml` from GitHub and sends no account data.

What the CLIs it asks do with their own logins:

- Agenty never reads `~/.codex/auth.json`. Codex is queried only through its own CLI, which manages its own credentials, refreshing and saving them as needed. The Codex account email comes from there too.
- Agenty never reads `~/.grok/auth.json`. Grok is queried only through its own CLI, which manages its own credentials, refreshing and saving them as needed.
- OpenCode Go is read only by asking the `opencode` CLI (`opencode api get /api/experimental/usage/limits`). Agenty never reads OpenCode's credentials or database. While answering, OpenCode may refresh and save its own login, and starts its background service if it is not running. The OpenCode workspace name comes from the same answer.

## Keychain access

Agenty reads Claude Code's login from the Keychain item "Claude Code-credentials" by running `/usr/bin/security`, the same tool Claude Code uses to save it. macOS lets `security` read the item, so no permission dialog appears: not on first run, not after an update, and not after a build from source.

Up to 0.5.0, Agenty read the item directly, and macOS asked again every few hours, because each Claude Code token refresh resets the item's access list. Update to 0.5.1 or later if you still see that dialog.

If macOS does ask and you click **Deny**, the app stops asking and shows "Keychain access denied" until you press **Retry** or relaunch the app.

If Claude Code keeps its login in `~/.claude/.credentials.json`, Agenty reads that file too.

## Install

Download `Agenty-<version>-arm64.zip` from the [Releases page](https://github.com/vuxng/agenty/releases), unzip it and move `Agenty.app` to Applications. The app is signed with a Developer ID and notarized by Apple, so it opens normally.

To check the download, put the `.sha256` file from the same release next to the zip and run:

```sh
shasum -a 256 -c Agenty-<version>-arm64.zip.sha256
```

### Updates

From 0.2.0 on, Agenty checks for a new version once a day and asks before installing it. You can turn the daily check off, or check now, in Settings › General. If you are on 0.1.x, download the latest release by hand once; later versions arrive by themselves.

## iPhone

The same repository builds **Agenty for iPhone**: Usage, Widgets, and Settings, with on-device sign-in for Claude, Codex, Grok, and OpenCode Go. Sessions stay in the iPhone Keychain and `WKWebsiteDataStore`. There is no relay server.

```sh
xcodegen generate && open Agenty.xcodeproj
```

In Xcode, pick the **AgentyiOS** scheme, select your team under Signing & Capabilities for **AgentyiOS** and **AgentyWidgets**, then run on your iPhone. Debug builds use `io.github.vuxng.Agenty.ios.dev`. Home Screen widgets read the last snapshot the app wrote; if the App Group entitlement is unavailable, the app falls back to its own Application Support folder.

### Xcode Cloud and TestFlight

`Agenty.xcodeproj` stays gitignored. Xcode Cloud runs `ci_scripts/ci_post_clone.sh`, which installs XcodeGen if needed and generates the project plus the shared **AgentyiOS** scheme (Archive uses Release).

Register these Release bundle IDs in App Store Connect before connecting Xcode Cloud:

| Target | Release bundle ID |
|---|---|
| AgentyiOS | `io.github.vuxng.Agenty.ios` |
| AgentyWidgets | `io.github.vuxng.Agenty.ios.widgets` |

Also create the App Group `group.io.github.vuxng.Agenty` and enable it on both IDs. In the Xcode Cloud workflow, archive **AgentyiOS** with Deployment Preparation set to TestFlight. `ITSAppUsesNonExemptEncryption` is `false`, so TestFlight does not ask about export compliance on each build.

## Build from source

```sh
brew install xcodegen && xcodegen generate && open Agenty.xcodeproj
```

A Debug build, which is what Run in Xcode makes, is **Agenty Dev** (`io.github.vuxng.Agenty.dev`) and shows "DEV" in the popover footer. It has its own settings, login item and permissions, so it runs alongside an installed Agenty without touching it, and it never checks for updates. Release builds keep the official identity, `io.github.vuxng.Agenty`, which updates depend on.

Run the core tests with:

```sh
swift test --package-path Packages/UsageCore
```

After changing UI strings, regenerate the String Catalog entries and add a Vietnamese (`vi`) translation, state `translated`, for every new key. Build first, then sync from the build's `.stringsdata` files:

```sh
xcrun xcstringstool sync App/Resources/Localizable.xcstrings \
  --stringsdata build/DerivedData/Build/Intermediates.noindex/Agenty.build/Debug/Agenty.build/Objects-normal/arm64/*.stringsdata
```

Build a release zip with `scripts/build-release.sh <version>`; the result is in `build/`. It is ad-hoc signed unless you set `SIGN_IDENTITY` and `TEAM_ID`, which sign it with that Developer ID. Also set `NOTARY_KEYCHAIN_PROFILE` (a `notarytool store-credentials` profile) to notarize it.

## Branches & releases

- `dev` is the default branch. Open pull requests against it; they are squash-merged.
- CI checks workflows with actionlint and zizmor. Dependabot opens weekly grouped updates for GitHub Actions and Swift packages against `dev`. Dependabot does not see Sparkle, which is pinned in `project.yml`; bump it by hand.
- `stable` holds released code only. Every merge into `stable` is a release.
- To release, raise `MARKETING_VERSION` in `project.yml` on `dev`, open a pull request from `dev` to `stable`, and merge it with a merge commit. CI then signs and notarizes the app and publishes the `vX.Y.Z` release. The `version-check` job blocks the pull request if that version is already released.
- For a hotfix, branch off `stable`, raise the patch version, and merge into `stable`. Then open a pull request from `stable` to `dev` so the fix comes back.
- Maintainers set up the signing secrets once with `scripts/setup-release-secrets.sh`.
- Verify a release zip's build provenance with `gh attestation verify <zip> --repo vuxng/agenty`.
- Each release also carries `appcast.xml`, the feed the app reads from `releases/latest/download/appcast.xml`. It is signed with the Sparkle EdDSA key in the `SPARKLE_ED_PRIVATE_KEY` secret, and the release fails if that key does not match `SUPublicEDKey` in `project.yml`. Keep a copy of the key outside the Keychain. If it is lost, installed copies can no longer be updated: generate a new key, ship a release with the new `SUPublicEDKey`, and users must download that release by hand.
- A release is accepted only after two checks on the published release. The appcast and the asset list alone do not count.
  1. Download `Agenty-<version>-arm64.zip` and its `.sha256` from the release page, not from the build output. Check the checksum, the signature and notarization (`codesign --verify --deep --strict -v` and `spctl -a -vv` on the unzipped app), and the build provenance (`gh attestation verify <zip> --repo vuxng/agenty`).
  2. Install the previous release on a disposable install, never the Agenty you use, and let Sparkle find the new version from the public appcast and install it. Confirm the app now reports the new version. Run this check only under a separate macOS user account, never your own. A copy in a temporary folder is not enough: it still writes Sparkle settings such as `SULastCheckTime` to your real preferences.

## License

MIT. See [LICENSE](LICENSE).

The Claude, Codex, Grok and OpenCode logos in `App/Assets.xcassets` are trademarks of Anthropic, OpenAI, xAI and Anomaly respectively. The OpenCode logo is used only to identify the OpenCode service, without implying any endorsement. They are not covered by the MIT license, and Agenty is not affiliated with or endorsed by any of these companies. The Claude, Codex and Grok SVG paths come from [lobehub/lobe-icons](https://github.com/lobehub/lobe-icons) (MIT).
