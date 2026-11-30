# Rooibos

A small macOS menu bar app that keeps the edges of your screen tidy while you move windows around.

- **A black menu bar** that hides the notch. When no window reaches the top of the screen, it slides up out of the way.
- **Rounded screen corners** that match the MacBook's top corners and change to the focused window's own corner radius as it gets close.
- **Window shortcuts** that glide the focused window to a half, quarter, third, full size or another display.

That's all it does, on purpose.

## Install

Needs macOS 14 or later. Download `Rooibos-<version>.zip` from the [latest release](https://github.com/rowoldtw/rooibos/releases/latest), unzip it and move Rooibos to Applications.

It isn't notarized by Apple, so the first time macOS won't open it: open it once, then go to System Settings → Privacy & Security and click **Open Anyway** (or run `xattr -dr com.apple.quarantine /Applications/Rooibos.app`).

Or build it yourself, with Xcode's command line tools:

```sh
git clone https://github.com/rowoldtw/rooibos.git
cd rooibos
./scripts/install.sh
open /Applications/Rooibos.app
```

The first time it opens, allow Rooibos under System Settings → Privacy & Security → Accessibility. It needs that to move windows and follow them. Settings (from its menu bar icon) has Open at login, whether the bar slides away, which corners are rounded and whether they follow windows, the glide speed, gaps between windows, and every shortcut.

The default shortcuts follow Rectangle's: ⌃⌥ with the arrows for halves, U I J K for quarters, D F G E T for thirds, Return to maximize, C to center, ⌃⌥⌘ with the arrows to move to another display. Turn off Rectangle's or Raycast's if they clash.

## Building and testing

```sh
swift build
swift test
```

## Credits

The window engine is [Loop](https://github.com/MrKai77/Loop)'s, the corners are [Fillet](https://github.com/QuantIntellect/fillet)'s, and the menu bar overlay follows [Thaw](https://github.com/thaw-app/Thaw)'s. See [THIRD_PARTY.md](THIRD_PARTY.md). Rooibos is GPL-3.0.
