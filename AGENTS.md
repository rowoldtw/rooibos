# AGENTS.md

Guidance for coding agents working on Rooibos.

## What it does

Rooibos keeps the edges of a Mac's screen tidy while windows move: a black menu bar that hides the notch and slides away when no window reaches the top, rounded screen corners that follow the focused window, and shortcuts that glide windows into place.

## What's here

A Swift package, no Xcode project. `swift build`, `swift test`; `scripts/build.sh` builds a release `Rooibos.app` in `.build/`, and `scripts/install.sh` builds it and copies it to `/Applications`.

| Where | What |
| --- | --- |
| `Sources/Rooibos/App/` | The app: its menu bar icon, and the Settings window (`Settings.swift`, a sidebar page per part). |
| `Sources/Rooibos/MenuBar/` | The black bar (`MenuBar.swift`) and how it slides with the top corners (`MenuBarRetract.swift`). |
| `Sources/Rooibos/Corners/` | The rounded corners (`Corners.swift`, from Fillet), following the focused window (`FocusedWindowTracker.swift`, `CornerFollow.swift`). |
| `Sources/Rooibos/Windows/` | Window shortcuts (`WindowShortcuts.swift`) on Loop's engine (`Loop/`). `WindowGlide.swift` lets the corners and bar move with each glide. |
| `Tests/RooibosTests/` | Tests for what doesn't need a screen. |
| `THIRD_PARTY.md` | Where code came from, and its licences. |

## How the parts fit

- The bar is a click-through panel one level below the menu bar's items, on every Space, hidden in full-screen Spaces.
- The corners sit in a private WindowServer space pinned above every normal Space, so they stay put through Space switches.
- One spring per display (`MenuBarRetract`) drives the bar sliding and the top corners hanging under it, redrawn in one Core Animation transaction.
- Loop's `WindowTransformAnimation` runs each glide on its own thread and reports progress to `WindowGlide.observer` (the corners).
- The bar announces which displays it's showing on (`MenuBarAnnouncement`, a distributed notification, `com.rowoldtw.rooibos.menuBar`, re-sent on `…menuBar.ask`), so the Muta Obsidian plugin can grow its notch window out of the bar.
- When the Muta plugin tucks its preview into a screen corner , it says which (`com.rowoldtw.muta.tuck`, asked again with `…tuck.ask`); `CornersOverlay.tuck()` rounds that corner out while the cursor's on it (`peek`) until it comes out or its app quits, and answers `com.rowoldtw.rooibos.tuck.drawn` so the plugin knows not to draw its own.
- Settings use `Defaults` under `rooibos_<area>_<name>` keys, never with a dot (macOS sends no change notice for a dotted key).

## Releasing

1. Set `CFBundleShortVersionString` in `Resources/Info.plist` to the new version.
2. Commit, tag that commit with the same version (`git tag 0.2.0`) and push `main` and the tag.

`.github/workflows/release.yml` tests it, builds it for Apple silicon and Intel (`scripts/build.sh`), zips it and publishes the release. Its notes are the `feat:` and `fix:` commits since the previous tag, or `releases/<tag>.md` when there is one; `scripts/release-notes.sh <tag>` previews them. The app is signed ad hoc, not notarized.

## Working style

- Work on `main` for now; branch for anything risky.
- Never take control of the user's screen (synthetic clicks or keys, focusing windows). Ask the user to check things on screen and say exactly what to try.
- Prefer a test in `Tests/RooibosTests` over checking on screen.
- Respect Reduce motion: switch and move without animating.
- Commits use Conventional Commits (`feat:`, `fix:`, `chore:`, …).
