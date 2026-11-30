# AGENTS.md

Guidance for coding agents working on Rooibos.

## Scope

Rooibos keeps the edges of a Mac's screen tidy while windows move: a black menu bar that hides the notch and slides away when no window reaches the top, rounded screen corners that follow the focused window, and shortcuts that glide windows into place. Work that makes those three better is in scope. Anything else isn't, however small.

**Not doing:**
- Anything in or around the notch (music, shelf, calendar, HUDs, activities).
- Menu bar looks beyond the black bar: no colors, glass, shapes or borders. Options stay to turning parts of the three on or off and how windows land (glide, gaps); no new looks to tune.
- Integrations with other apps, coding agents, a command line, URL schemes or a plugin API.
- Presets, themes, hot corners, the lid fold.
- A website, notarized releases or an updater, until the owner asks.

When a request falls outside this, say so and suggest parking it in [IDEAS.md](IDEAS.md) rather than building it.

## What's here

A Swift package, no Xcode project. `swift build`, `swift test`, and `scripts/install.sh` builds a release `Rooibos.app` and copies it to `/Applications`.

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
- Settings use `Defaults` under `rooibos_<area>_<name>` keys, never with a dot (macOS sends no change notice for a dotted key).

## Working style

- Work on `main` for now; branch for anything risky.
- Never take control of the user's screen (synthetic clicks or keys, focusing windows). Ask the user to check things on screen and say exactly what to try.
- Prefer a test in `Tests/RooibosTests` over checking on screen.
- Respect Reduce motion: switch and move without animating.
- Commits use Conventional Commits (`feat:`, `fix:`, `chore:`, …).
